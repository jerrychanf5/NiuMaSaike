import Foundation
import CoreGraphics

/// Raw RGBA8 pixel buffer helper for safe, deterministic, zero-ambiguity pixel manipulation.
public struct RGBAImageBuffer: Sendable {
    public static let maxDimension = 16_384
    public static let maxPixels = 64_000_000
    public let width: Int
    public let height: Int
    /// Tightly packed RGBA bytes (`width * height * 4`), row-major from top-left (y=0 at top).
    public var bytes: [UInt8]

    public init(width: Int, height: Int, bytes: [UInt8]) {
        if let valid = RGBAImageBuffer(validatingWidth: width, height: height, bytes: bytes) { self = valid }
        else { self.width = 0; self.height = 0; self.bytes = [] }
    }
    public init?(validatingWidth width: Int, height: Int, bytes: [UInt8]) {
        let (pixels, po) = width.multipliedReportingOverflow(by: height)
        let (count, bo) = pixels.multipliedReportingOverflow(by: 4)
        guard width > 0, height > 0, width <= Self.maxDimension, height <= Self.maxDimension,
              !po, pixels <= Self.maxPixels, !bo, bytes.count >= count else { return nil }
        self.width = width; self.height = height; self.bytes = Array(bytes.prefix(count))
    }

    public init?(cgImage: CGImage) {
        let w = cgImage.width
        let h = cgImage.height
        let (pixels, po) = w.multipliedReportingOverflow(by: h)
        let (bytesPerRow, ro) = w.multipliedReportingOverflow(by: 4)
        let (count, bo) = bytesPerRow.multipliedReportingOverflow(by: h)
        guard w > 0, h > 0, w <= Self.maxDimension, h <= Self.maxDimension,
              !po, pixels <= Self.maxPixels, !ro, !bo else { return nil }
        var buffer = [UInt8](repeating: 0, count: count)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let ok = buffer.withUnsafeMutableBytes { ptr -> Bool in
            guard let ctx = CGContext(
                data: ptr.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return false }
            // Draw standard CGImage (origin bottom-left in CGContext maps top of image to row 0 in memory)
            ctx.interpolationQuality = .none
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        self.width = w
        self.height = h
        self.bytes = buffer
    }

    public func makeCGImage() -> CGImage? {
        let (bytesPerRow, ro) = width.multipliedReportingOverflow(by: 4)
        let (count, bo) = bytesPerRow.multipliedReportingOverflow(by: height)
        guard width > 0, height > 0, !ro, !bo, bytes.count >= count else { return nil }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        // Force opaque sRGB output (alpha stripped/255) so zero alpha-channel side channels exist
        let bitmapInfo = CGImageAlphaInfo.noneSkipLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let data = Data(bytes)
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
            provider: provider,
            decode: nil,
            shouldInterpolate: false,
            intent: .defaultIntent
        )
    }

    @inline(__always)
    public func pixel(x: Int, y: Int) -> RGBColor {
        guard width > 0, height > 0 else { return RGBColor(r: 0, g: 0, b: 0) }
        let cx = max(0, min(width - 1, x))
        let cy = max(0, min(height - 1, y))
        let idx = (cy * width + cx) * 4
        guard idx >= 0, idx + 3 < bytes.count else { return RGBColor(r: 0, g: 0, b: 0) }
        return RGBColor(r: bytes[idx], g: bytes[idx + 1], b: bytes[idx + 2])
    }

    @inline(__always)
    public mutating func setOpaquePixel(x: Int, y: Int, color: RGBColor) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        let idx = (y * width + x) * 4
        guard idx >= 0, idx + 3 < bytes.count else { return }
        bytes[idx] = color.r
        bytes[idx + 1] = color.g
        bytes[idx + 2] = color.b
        bytes[idx + 3] = 255
    }
}

/// Implements Side-Channel Defenses:
/// 1. Halo Guard expansion (swallows ascenders, descenders, and subpixel anti-aliasing halos)
/// 2. Anti-Length Quantization + CSPRNG horizontal jitter (prevents character-count inference from box width)
/// 3. Strictly-outside perimeter background palette extraction (ZERO interior pixels read!)
/// 4. Outer-ring Edge Bleed Detector (warns if strokes still cross the expanded mask boundary)
public enum SideChannelDefense {
    /// Computes the final effective redaction rectangle with Halo Guard and optional Length Padding.
    /// SECURITY INVARIANT: Depends ONLY on userRect geometry, config, and CSPRNG — NEVER on secret pixels.
    /// UX INVARIANT: Scales halo proportionally on compact lines and expands length-padding rightward first
    /// so adjacent left labels (e.g. "开票金额 " / "姓名：") and neighboring lines stay crisp and unclipped.
    public static func computeEffectiveRect(
        userRect: PixelRect,
        imageWidth: Int,
        imageHeight: Int,
        config: SideChannelConfig,
        rng: inout SeededGenerator
    ) -> (effectiveRect: PixelRect, horizontalPaddingAdded: Double) {
        let detailed = computeEffectiveRectDetailed(userRect: userRect, imageWidth: imageWidth, imageHeight: imageHeight, config: config, rng: &rng)
        return (detailed.effectiveRect, detailed.horizontalPaddingAdded)
    }

    public static func computeEffectiveRectDetailed(
        userRect: PixelRect, imageWidth: Int, imageHeight: Int, config: SideChannelConfig, rng: inout SeededGenerator
    ) -> (effectiveRect: PixelRect, horizontalPaddingAdded: Double, lengthProtectionComplete: Bool) {
        guard imageWidth > 0, imageHeight > 0 else { return (PixelRect(x: 0, y: 0, width: 0, height: 0), 0, false) }
        let maxHalo = Double(max(0, config.haloGuardPixels))
        // Proportion-safe halo: preserves full halo on normal/Retina text while avoiding eating
        // adjacent lines or preceding labels on compact 1x chat screenshots.
        let vHalo = min(maxHalo, max(1.0, floor(userRect.height * 0.18)))
        let leftHalo = min(maxHalo, max(1.0, floor(userRect.height * 0.15)))
        let rightHalo = maxHalo

        var x = userRect.x - leftHalo
        let y = userRect.y - vHalo
        var w = userRect.width + leftHalo + rightHalo
        let h = userRect.height + vHalo * 2.0

        var extraHorizontal: Double = 0
        if config.lengthPaddingEnabled {
            let step = Double(max(8, config.lengthQuantizeStep))
            // Quantize width UP to next multiple of `step` so exact character width is obscured
            let quantizedW = ceil(w / step) * step
            let quantDelta = max(0, quantizedW - w)

            // Add cryptographic random horizontal jitter, expanding rightward into trailing whitespace
            // so left-aligned labels ("开票金额 " / "👍") are never chewed up.
            let jitterTotal = Double(rng.nextInt(in: 0...max(0, config.maxRandomJitterPixels)))
            extraHorizontal = quantDelta + jitterTotal
            w += extraHorizontal

            // If rightward expansion would exceed the image's right border, absorb overflow cleanly to the left
            let overflowRight = (x + w) - Double(imageWidth)
            if overflowRight > 0 {
                x = max(0, x - overflowRight)
            }
        }

        let raw = PixelRect(x: x, y: y, width: w, height: h)
        let clamped = raw.clamped(toWidth: imageWidth, height: imageHeight)
        return (clamped, extraHorizontal, clamped.width >= min(w, Double(imageWidth)))
    }

    /// Samples ONLY pixels STRICTLY OUTSIDE `excludingRect` (a ring 2...6px beyond the mask boundary).
    /// SECURITY INVARIANT: Never accesses any coordinate (x, y) inside `excludingRect`!
    /// Uses quantized color-histogram mode to isolate the dominant UI background color and ignore adjacent text strokes.
    public static func sampleOuterPerimeterPalette(
        from buffer: RGBAImageBuffer,
        excludingRect: PixelRect,
        excludingAllRects: [PixelRect] = []
    ) -> PerimeterPalette {
        let minX = Int(floor(excludingRect.x))
        let minY = Int(floor(excludingRect.y))
        let maxX = Int(ceil(excludingRect.maxX)) // exclusive upper bound
        let maxY = Int(ceil(excludingRect.maxY))

        let innerGap = 2
        let ringThickness = 5
        var buckets: [Int: (count: Int, sumR: Int, sumG: Int, sumB: Int)] = [:]

        func record(x: Int, y: Int) {
            guard x >= 0, x < buffer.width, y >= 0, y < buffer.height else { return }
            // Hard safety assertion: NEVER sample inside excludingRect
            if x >= minX && x < maxX && y >= minY && y < maxY { return }
            if excludingAllRects.contains(where: { x >= Int(floor($0.x)) && x < Int(ceil($0.maxX)) && y >= Int(floor($0.y)) && y < Int(ceil($0.maxY)) }) { return }
            let c = buffer.pixel(x: x, y: y)
            // Quantize to 16-level buckets (4 bits per channel) to find dominant background cluster
            let key = ((Int(c.r) >> 4) << 8) | ((Int(c.g) >> 4) << 4) | (Int(c.b) >> 4)
            if var existing = buckets[key] {
                existing.count += 1
                existing.sumR += Int(c.r)
                existing.sumG += Int(c.g)
                existing.sumB += Int(c.b)
                buckets[key] = existing
            } else {
                buckets[key] = (1, Int(c.r), Int(c.g), Int(c.b))
            }
        }

        let outerLeft = max(0, minX - innerGap - ringThickness)
        let outerRight = min(buffer.width - 1, maxX + innerGap + ringThickness)
        let outerTop = max(0, minY - innerGap - ringThickness)
        let outerBottom = min(buffer.height - 1, maxY + innerGap + ringThickness)

        // Top and bottom bands outside mask
        for offset in innerGap..<(innerGap + ringThickness) {
            let ty = minY - 1 - offset
            let by = maxY + offset
            let step = max(1, (outerRight - outerLeft) / 64)
            var x = outerLeft
            while x <= outerRight {
                if ty >= 0 { record(x: x, y: ty) }
                if by < buffer.height { record(x: x, y: by) }
                x += step
            }
        }

        // Left and right bands outside mask
        for offset in innerGap..<(innerGap + ringThickness) {
            let lx = minX - 1 - offset
            let rx = maxX + offset
            let step = max(1, (outerBottom - outerTop) / 32)
            var y = outerTop
            while y <= outerBottom {
                if lx >= 0 { record(x: lx, y: y) }
                if rx < buffer.width { record(x: rx, y: y) }
                y += step
            }
        }

        guard let best = buckets.values.max(by: { $0.count < $1.count }), best.count > 0 else {
            return PerimeterPalette(backgroundColor: RGBColor(r: 245, g: 246, b: 248))
        }

        let dominant = RGBColor(
            r: UInt8(best.sumR / best.count),
            g: UInt8(best.sumG / best.count),
            b: UInt8(best.sumB / best.count)
        )
        return PerimeterPalette(backgroundColor: dominant)
    }

    /// Inspects the 2px exterior ring immediately outside `effectiveRect` for high-contrast stroke fragments
    /// (ascenders, descenders, clipped character edges) that could act as side-channel anchors.
    public static func detectEdgeBleed(
        in buffer: RGBAImageBuffer,
        aroundRect rect: PixelRect,
        backgroundColor: RGBColor
    ) -> (detected: Bool, contrastRatio: Double) {
        let minX = Int(floor(rect.x))
        let minY = Int(floor(rect.y))
        let maxX = Int(ceil(rect.maxX))
        let maxY = Int(ceil(rect.maxY))

        let bgLum = backgroundColor.luminance
        var totalSamples = 0
        var highContrastSamples = 0
        let contrastThreshold = 0.28

        func check(x: Int, y: Int) {
            guard x >= 0, x < buffer.width, y >= 0, y < buffer.height else { return }
            if x >= minX && x < maxX && y >= minY && y < maxY { return }
            totalSamples += 1
            let lum = buffer.pixel(x: x, y: y).luminance
            if abs(lum - bgLum) >= contrastThreshold {
                highContrastSamples += 1
            }
        }

        for y in (minY - 2)...(maxY + 1) { for x in (minX - 2)...(maxX + 1) {
            if x < minX || x >= maxX || y < minY || y >= maxY { check(x: x, y: y) }
        }}

        guard totalSamples > 0 else { return (false, 0) }
        let ratio = Double(highContrastSamples) / Double(totalSamples)
        // Flag if >14% of immediate boundary pixels show strong contrast against local background
        return (ratio > 0.14, ratio)
    }

    /// Same exterior-ring stroke bleed check, but ignores boundary pixels that are already covered
    /// by another adjacent redaction region (preventing false positives between stacked redacted lines).
    public static func detectEdgeBleedExcludingCovered(
        in buffer: RGBAImageBuffer,
        aroundRect rect: PixelRect,
        allCoveredRects: [PixelRect],
        backgroundColor: RGBColor
    ) -> (detected: Bool, contrastRatio: Double) {
        let minX = Int(floor(rect.x))
        let minY = Int(floor(rect.y))
        let maxX = Int(ceil(rect.maxX))
        let maxY = Int(ceil(rect.maxY))

        let bgLum = backgroundColor.luminance
        var totalSamples = 0
        var highContrastSamples = 0
        let contrastThreshold = 0.28

        func isCoveredByAny(x: Int, y: Int) -> Bool {
            let px = Double(x)
            let py = Double(y)
            return allCoveredRects.contains { r in
                px >= floor(r.x) && px < ceil(r.maxX) && py >= floor(r.y) && py < ceil(r.maxY)
            }
        }

        func check(x: Int, y: Int) {
            guard x >= 0, x < buffer.width, y >= 0, y < buffer.height else { return }
            if isCoveredByAny(x: x, y: y) { return }
            totalSamples += 1
            let lum = buffer.pixel(x: x, y: y).luminance
            if abs(lum - bgLum) >= contrastThreshold {
                highContrastSamples += 1
            }
        }

        for y in (minY - 2)...(maxY + 1) { for x in (minX - 2)...(maxX + 1) {
            if x < minX || x >= maxX || y < minY || y >= maxY { check(x: x, y: y) }
        }}

        guard totalSamples > 0 else { return (false, 0) }
        let ratio = Double(highContrastSamples) / Double(totalSamples)
        return (ratio > 0.14, ratio)
    }
}
