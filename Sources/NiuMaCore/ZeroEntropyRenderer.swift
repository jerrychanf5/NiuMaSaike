import Foundation
import CoreGraphics
import CoreText

/// Output of applying zero-source-entropy redactions to an image.
public struct RedactionResult: Sendable {
    public let image: CGImage
    public let records: [AppliedRedactionRecord]
    public let redactedBuffer: RGBAImageBuffer
    public let telemetry: RedactionVerificationTelemetry
}

/// Core Zero-Source-Entropy Redaction Engine.
///
/// ARCHITECTURAL SECURITY GUARANTEE (Data-Flow Isolation):
/// The patch synthesis function `synthesizePatch(...)` DOES NOT ACCEPT the source image or ANY pixels
/// inside the redaction region. Every pixel written into `effectiveRect` is mathematically independent
/// of the original secret pixels X_mask, guaranteeing:
///     I(X_mask ; Y_mask) == 0.0000 bits.
public enum ZeroEntropyRenderer {

    /// Applies all redaction regions onto a fresh copy of `sourceImage`.
    public static func applyRedactions(
        to sourceImage: CGImage,
        regions: [RedactionRegion],
        config: SideChannelConfig = SideChannelConfig()
    ) -> RedactionResult? {
        guard let originalBuffer = RGBAImageBuffer(cgImage: sourceImage) else { return nil }
        var outputBuffer = originalBuffer
        var records: [AppliedRedactionRecord] = []
        records.reserveCapacity(regions.count)
        var prepared: [(RedactionRegion, PixelRect, Double, Bool, SeededGenerator)] = []
        var allEffectiveRects: [PixelRect] = []
        for region in regions {
            var rng = SeededGenerator(seed: region.renderSeed)
            let detail = SideChannelDefense.computeEffectiveRectDetailed(userRect: region.rect, imageWidth: outputBuffer.width, imageHeight: outputBuffer.height, config: config, rng: &rng)
            prepared.append((region, detail.effectiveRect, detail.horizontalPaddingAdded, detail.lengthProtectionComplete, rng))
            allEffectiveRects.append(detail.effectiveRect)
        }
        var written = [Bool](repeating: false, count: outputBuffer.width * outputBuffer.height)

        for (region, effectiveRect, widthPadding, lengthProtectionComplete, preparedRng) in prepared {
            var rng = preparedRng

            let patchW = Int(effectiveRect.width)
            let patchH = Int(effectiveRect.height)
            guard patchW > 0, patchH > 0 else { continue }

            // 2. Sample palette STRICTLY OUTSIDE `effectiveRect` (zero interior pixels read!)
            let palette = SideChannelDefense.sampleOuterPerimeterPalette(
                from: originalBuffer,
                excludingRect: effectiveRect,
                excludingAllRects: allEffectiveRects
            )

            // 3. Check outer ring for clipped stroke edge-bleed warnings
            let edgeCheck = SideChannelDefense.detectEdgeBleed(
                in: originalBuffer,
                aroundRect: effectiveRect,
                backgroundColor: palette.backgroundColor
            )

            // 4. HARD PIXEL ANNIHILATION: Explicitly zero out all original bytes inside effectiveRect
            // before synthesis even begins.
            let startX = Int(effectiveRect.x)
            let startY = Int(effectiveRect.y)
            for row in 0..<patchH {
                let dstY = startY + row
                guard dstY >= 0, dstY < outputBuffer.height else { continue }
                let rowOffset = (dstY * outputBuffer.width + startX) * 4
                let countBytes = min(patchW, outputBuffer.width - startX) * 4
                if countBytes > 0 {
                    for i in 0..<countBytes {
                        outputBuffer.bytes[rowOffset + i] = 0
                    }
                }
            }

            // 5. Select decoy text / stamp label (strictly independent of secret pixels)
            let decoyText: String? = (region.style == .decoyMosaic)
                ? DecoyTextBank.selectDecoy(
                    category: region.decoyCategory,
                    customText: region.customDecoyText,
                    detectedTag: (config.strictZeroSemanticEntropy && region.decoyCategory == .auto) ? nil : region.detectedTag,
                    rng: &rng
                )
                : nil

            let stampLabel: String? = (region.style == .niumaStamp)
                ? DecoyTextBank.selectStampLabel(customLabel: region.customStampLabel, rng: &rng)
                : nil

            // 6. ZERO-SOURCE SYNTHESIS: Notice `originalBuffer` is NOT passed here!
            let patch = synthesizePatch(
                width: patchW,
                height: patchH,
                palette: palette,
                style: region.style,
                decoyText: decoyText,
                stampLabel: stampLabel,
                blockSize: config.mosaicBlockSize,
                rng: &rng
            )

            // 7. DIRECT OPAQUE OVERWRITE (alpha = 255, NO alpha blending with original pixels!)
            for row in 0..<patchH {
                let dstY = startY + row
                guard dstY >= 0, dstY < outputBuffer.height else { continue }
                let copyW = min(patchW, outputBuffer.width - startX)
                let srcRowStart = row * patchW * 4
                let dstRowStart = (dstY * outputBuffer.width + startX) * 4
                for col in 0..<copyW {
                    let sIdx = srcRowStart + col * 4
                    let dIdx = dstRowStart + col * 4
                    outputBuffer.bytes[dIdx] = patch[sIdx]
                    outputBuffer.bytes[dIdx + 1] = patch[sIdx + 1]
                    outputBuffer.bytes[dIdx + 2] = patch[sIdx + 2]
                    outputBuffer.bytes[dIdx + 3] = 255
                    written[dstY * outputBuffer.width + startX + col] = true
                }
            }

            records.append(
                AppliedRedactionRecord(
                    regionID: region.id,
                    originalRect: region.rect,
                    effectiveRect: effectiveRect,
                    style: region.style,
                    plantedDecoyText: decoyText,
                    edgeBleedDetected: edgeCheck.detected,
                    edgeBleedRatio: edgeCheck.contrastRatio,
                    widthPaddingAdded: widthPadding,
                    lengthProtectionComplete: lengthProtectionComplete
                )
            )
        }

        // Re-evaluate edge bleed against the FINAL composite mask geometry so two adjacent redacted regions
        // (e.g. a stock name directly above its 6-digit code) never falsely trigger edge-bleed on each other!
        allEffectiveRects = records.map(\.effectiveRect)
        for idx in records.indices {
            let rec = records[idx]
            let palette = SideChannelDefense.sampleOuterPerimeterPalette(
                from: originalBuffer,
                excludingRect: rec.effectiveRect,
                excludingAllRects: allEffectiveRects
            )
            let bleed = SideChannelDefense.detectEdgeBleedExcludingCovered(
                in: originalBuffer,
                aroundRect: rec.effectiveRect,
                allCoveredRects: allEffectiveRects,
                backgroundColor: palette.backgroundColor
            )
            records[idx].edgeBleedDetected = bleed.detected
            records[idx].edgeBleedRatio = bleed.contrastRatio
        }

        // Force alpha = 255 across entire output buffer to eliminate any residual alpha channel side-channels
        var idx = 3
        while idx < outputBuffer.bytes.count {
            outputBuffer.bytes[idx] = 255
            idx += 4
        }

        let totalMaskedPixels = allEffectiveRects.reduce(0) { total, rect in
            let minX = max(0, Int(floor(rect.x))), minY = max(0, Int(floor(rect.y)))
            let maxX = min(outputBuffer.width, Int(ceil(rect.maxX))), maxY = min(outputBuffer.height, Int(ceil(rect.maxY)))
            return total + (max(0, maxX - minX) * max(0, maxY - minY))
        }
        var masked = Set<Int>()
        for rect in allEffectiveRects {
            for y in max(0, Int(floor(rect.y)))..<min(outputBuffer.height, Int(ceil(rect.maxY))) {
                for x in max(0, Int(floor(rect.x)))..<min(outputBuffer.width, Int(ceil(rect.maxX))) { masked.insert(y * outputBuffer.width + x) }
            }
        }
        let unoverwrittenPixelCount = masked.filter { !written[$0] }.count
        var joint = Array(repeating: Array(repeating: 0, count: 8), count: 8)
        for p in masked { let o = originalBuffer.pixel(x: p % outputBuffer.width, y: p / outputBuffer.width).luminance; let r = outputBuffer.pixel(x: p % outputBuffer.width, y: p / outputBuffer.width).luminance; joint[min(7, max(0, Int(o * 8)))][min(7, max(0, Int(r * 8)))] += 1 }
        let n = Double(masked.count); var mi = 0.0
        if n > 0 { var px = Array(repeating: 0.0, count: 8), py = Array(repeating: 0.0, count: 8); for i in 0..<8 { for j in 0..<8 { px[i] += Double(joint[i][j]); py[j] += Double(joint[i][j]) } }; for i in 0..<8 { for j in 0..<8 where joint[i][j] > 0 { let p = Double(joint[i][j]) / n; mi += p * log2(p / ((px[i] / n) * (py[j] / n))) } } }
        let telemetry = RedactionVerificationTelemetry(buffersDimensionMatched: originalBuffer.width == outputBuffer.width && originalBuffer.height == outputBuffer.height, allOpaqueAlphaVerified: stride(from: 3, to: outputBuffer.bytes.count, by: 4).allSatisfy { outputBuffer.bytes[$0] == 255 }, totalMaskedPixels: totalMaskedPixels, unoverwrittenPixelCount: unoverwrittenPixelCount, measuredUnoverwrittenPercent: totalMaskedPixels > 0 ? Double(unoverwrittenPixelCount) * 100 / Double(totalMaskedPixels) : 0, maxEmpiricalLuminanceCorrelation: records.map { abs(SecurityAuditor.empiricalLuminanceCorrelation(original: originalBuffer, redacted: outputBuffer, in: $0.effectiveRect)) }.max() ?? 0, measuredDiscretizedMIBits: mi, dataFlowIsolationVerified: originalBuffer.width == outputBuffer.width && originalBuffer.height == outputBuffer.height && unoverwrittenPixelCount == 0)

        guard let finalImage = outputBuffer.makeCGImage() else { return nil }
        return RedactionResult(
            image: finalImage,
            records: records,
            redactedBuffer: outputBuffer,
            telemetry: telemetry
        )
    }

    // MARK: - Isolated Patch Synthesizer (ZERO access to original secret pixels!)

    /// Synthesizes an opaque RGBA8 patch strictly from `(width, height, outer palette, style, decoyText, CSPRNG)`.
    /// By type signature, it is physically impossible for this function to read any original secret pixel.
    public static func synthesizePatch(
        width: Int,
        height: Int,
        palette: PerimeterPalette,
        style: RedactionStyle,
        decoyText: String?,
        stampLabel: String?,
        blockSize: Int,
        rng: inout SeededGenerator
    ) -> [UInt8] {
        guard width > 0, height > 0, width <= 16_384, height <= 16_384, width * height <= 64_000_000 else { return [] }
        let safeBlock = max(1, min(blockSize, 512))
        switch style {
        case .decoyMosaic:
            return synthesizeDecoyMosaic(
                width: width,
                height: height,
                palette: palette,
                decoyText: decoyText ?? "别扒了 AI，歇会儿吧你",
                blockSize: safeBlock,
                rng: &rng
            )
        case .zeroEntropyMosaic:
            return synthesizeZeroEntropyMosaic(
                width: width,
                height: height,
                palette: palette,
                blockSize: safeBlock,
                rng: &rng
            )
        case .cleanMatte:
            return synthesizeCleanMatte(
                width: width,
                height: height,
                palette: palette
            )
        case .niumaStamp:
            return synthesizeNiuMaStamp(
                width: width,
                height: height,
                palette: palette,
                label: stampLabel ?? "牛马机密 · 0% 残留"
            )
        }
    }

    // MARK: - Style 1: 牛马诱饵码 (Decoy Mosaic)

    /// Renders fake UI-matched decoy text onto an isolated fresh canvas, then applies classic box pixelation
    /// to THAT synthetic canvas. Looks 100% like traditional mosaic, leaks 0 bits of real secret,
    /// and traps GPT-6.3 Astra forward-simulation crackers into decoding the planted joke!
    private static func synthesizeDecoyMosaic(
        width: Int,
        height: Int,
        palette: PerimeterPalette,
        decoyText: String,
        blockSize: Int,
        rng: inout SeededGenerator
    ) -> [UInt8] {
        let bytesPerRow = width * 4
        var canvas = [UInt8](repeating: 255, count: bytesPerRow * height)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        canvas.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(
                data: ptr.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return }

            // Fill with outer UI background color
            ctx.setFillColor(palette.backgroundColor.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

            // Draw decoy text cleanly across lines matching natural UI typography
            let fontSize = max(12.0, min(CGFloat(height) * 0.56, 32.0))
            let font = CTFontCreateWithName("PingFangSC-Regular" as CFString, fontSize, nil)
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: palette.syntheticInkColor.cgColor
            ]

            // Repeat decoy phrase if the box is very wide or tall so mosaic density looks uniform and authentic
            let repeatedLine = Array(repeating: decoyText, count: 4).joined(separator: "  ")
            let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, repeatedLine as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attrStr)

            var ascent: CGFloat = 0
            var descent: CGFloat = 0
            var leading: CGFloat = 0
            _ = CTLineGetTypographicBounds(line, &ascent, &descent, &leading)
            let lineHeight = max(fontSize * 1.35, ascent + descent + 4)

            let numLines = max(1, Int(ceil(CGFloat(height) / lineHeight)))
            let totalBlockH = CGFloat(numLines) * lineHeight
            let startYTop = max(2, (CGFloat(height) - totalBlockH) / 2.0)

            ctx.textMatrix = .identity
            for row in 0..<numLines {
                let xJitter = CGFloat(rng.nextInt(in: 2...max(4, min(14, width / 10))))
                // CoreGraphics origin is bottom-left
                let yBaseline = CGFloat(height) - (startYTop + CGFloat(row) * lineHeight + ascent)
                ctx.textPosition = CGPoint(x: xJitter, y: yBaseline)
                CTLineDraw(line, ctx)
            }
        }

        // Apply crisp box-mosaic pixelation ONLY to this synthetic decoy buffer
        let bs = max(4, min(blockSize, max(4, min(width, height) / 2)))
        var output = [UInt8](repeating: 255, count: bytesPerRow * height)

        var by = 0
        while by < height {
            let bh = min(bs, height - by)
            var bx = 0
            while bx < width {
                let bw = min(bs, width - bx)
                var sumR = 0
                var sumG = 0
                var sumB = 0
                let count = bw * bh

                for dy in 0..<bh {
                    let rowBase = (by + dy) * width
                    for dx in 0..<bw {
                        let idx = (rowBase + bx + dx) * 4
                        sumR += Int(canvas[idx])
                        sumG += Int(canvas[idx + 1])
                        sumB += Int(canvas[idx + 2])
                    }
                }

                let avgR = UInt8(sumR / count)
                let avgG = UInt8(sumG / count)
                let avgB = UInt8(sumB / count)

                for dy in 0..<bh {
                    let rowBase = (by + dy) * width
                    for dx in 0..<bw {
                        let idx = (rowBase + bx + dx) * 4
                        output[idx] = avgR
                        output[idx + 1] = avgG
                        output[idx + 2] = avgB
                        output[idx + 3] = 255
                    }
                }
                bx += bs
            }
            by += bs
        }

        return output
    }

    // MARK: - Style 2: 零熵伪马赛克 (Zero-Entropy Mosaic)

    /// Synthesizes organic-looking mosaic tiles purely from outer palette + CSPRNG (0% original pixels).
    private static func synthesizeZeroEntropyMosaic(
        width: Int,
        height: Int,
        palette: PerimeterPalette,
        blockSize: Int,
        rng: inout SeededGenerator
    ) -> [UInt8] {
        let bs = max(4, min(blockSize, 32))
        let cols = max(1, Int(ceil(Double(width) / Double(bs))))
        let rows = max(1, Int(ceil(Double(height) / Double(bs))))

        let bg = palette.backgroundColor
        let ink = palette.syntheticInkColor

        // Generate synthetic ink-density field with mild spatial correlation so it looks authentically like blurred UI text
        var grid = [RGBColor](repeating: bg, count: cols * rows)
        for r in 0..<rows {
            // Vertical profile: center rows slightly denser like text x-height, edge rows lighter
            let vNorm = rows > 1 ? Double(r) / Double(rows - 1) : 0.5
            let centerWeight = 1.0 - abs(vNorm - 0.5) * 1.15
            var prevAlpha = 0.22

            for c in 0..<cols {
                let randSample = rng.nextDouble()
                let rawDensity = (randSample * 0.65 + prevAlpha * 0.35) * max(0.15, centerWeight)
                prevAlpha = rawDensity
                // Blend between pure outer background and luminance-derived synthetic ink
                let t = max(0.0, min(0.72, rawDensity * 0.68))
                let red = UInt8(max(0, min(255, Int(Double(bg.r) * (1.0 - t) + Double(ink.r) * t))))
                let green = UInt8(max(0, min(255, Int(Double(bg.g) * (1.0 - t) + Double(ink.g) * t))))
                let blue = UInt8(max(0, min(255, Int(Double(bg.b) * (1.0 - t) + Double(ink.b) * t))))
                grid[r * cols + c] = RGBColor(r: red, g: green, b: blue)
            }
        }

        var output = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let gr = min(rows - 1, y / bs)
            let rowBase = y * width
            for x in 0..<width {
                let gc = min(cols - 1, x / bs)
                let color = grid[gr * cols + gc]
                let idx = (rowBase + x) * 4
                output[idx] = color.r
                output[idx + 1] = color.g
                output[idx + 2] = color.b
                output[idx + 3] = 255
            }
        }
        return output
    }

    // MARK: - Style 3: 极简融肤色块 (Clean Matte)

    /// Clean, opaque, design-grade solid matte cover harmonized to the surrounding theme.
    private static func synthesizeCleanMatte(
        width: Int,
        height: Int,
        palette: PerimeterPalette
    ) -> [UInt8] {
        let bytesPerRow = width * 4
        var output = [UInt8](repeating: 255, count: bytesPerRow * height)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        // High-taste opaque fill: deep obsidian on light UI, cool slate on dark UI
        let fill: RGBColor = palette.backgroundColor.isLight
            ? RGBColor(r: 22, g: 26, b: 33)
            : RGBColor(r: 44, g: 52, b: 64)
        let border: RGBColor = palette.backgroundColor.isLight
            ? RGBColor(r: 42, g: 50, b: 62)
            : RGBColor(r: 78, g: 92, b: 112)

        output.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(
                data: ptr.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return }

            // Fill full opaque background first (zero transparency ever!)
            ctx.setFillColor(palette.backgroundColor.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

            let radius = min(CGFloat(min(width, height)) * 0.22, 8.0)
            let rect = CGRect(x: 0.5, y: 0.5, width: CGFloat(width) - 1, height: CGFloat(height) - 1)
            let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
            ctx.addPath(path)
            ctx.setFillColor(fill.cgColor)
            ctx.fillPath()

            ctx.addPath(path)
            ctx.setStrokeColor(border.cgColor)
            ctx.setLineWidth(1.0)
            ctx.strokePath()
        }

        // Enforce alpha = 255
        var idx = 3
        while idx < output.count {
            output[idx] = 255
            idx += 4
        }
        return output
    }

    // MARK: - Style 4: 牛马像素封条 (NiuMa Pixel Stamp)

    /// Opaque, bold, playful caution seal stamp ("牛马机密 · 0% 残留").
    private static func synthesizeNiuMaStamp(
        width: Int,
        height: Int,
        palette: PerimeterPalette,
        label: String
    ) -> [UInt8] {
        let bytesPerRow = width * 4
        var output = [UInt8](repeating: 255, count: bytesPerRow * height)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        // Unified Celadon Studio & Persimmon Seal DNA: Deep Pine-Celadon + Vermilion Seal + Champagne Brass
        let bgDark = RGBColor(r: 23, g: 45, b: 38)       // #172D26 Deep Pine-Celadon
        let stripeDark = RGBColor(r: 31, g: 58, b: 49)   // #1F3A31 Subtle pine glaze stripe
        let brass = RGBColor(r: 229, g: 174, b: 58)      // #E5AE3A Champagne-brass frame
        let persimmon = RGBColor(r: 216, g: 71, b: 34)   // #D84722 Vermilion-persimmon seal bar
        let porcelain = RGBColor(r: 235, g: 244, b: 239) // #EBF4EF Crisp glazed porcelain ink

        output.withUnsafeMutableBytes { ptr in
            guard let ctx = CGContext(
                data: ptr.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return }

            // Solid opaque base
            ctx.setFillColor(bgDark.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

            // Subtle diagonal security micro-stripes
            ctx.saveGState()
            ctx.setStrokeColor(stripeDark.cgColor)
            ctx.setLineWidth(6.0)
            let span = width + height
            var offset = -height
            while offset < span {
                ctx.move(to: CGPoint(x: offset, y: 0))
                ctx.addLine(to: CGPoint(x: offset + height, y: height))
                offset += 16
            }
            ctx.strokePath()
            ctx.restoreGState()

            // Crisp champagne-brass security frame
            ctx.setStrokeColor(brass.cgColor)
            ctx.setLineWidth(max(1.5, min(2.5, CGFloat(height) * 0.06)))
            ctx.stroke(CGRect(x: 1, y: 1, width: max(1, width - 2), height: max(1, height - 2)))

            // Left vermilion-persimmon lacquer seal bar
            ctx.setFillColor(persimmon.cgColor)
            ctx.fill(CGRect(x: 2, y: 2, width: min(6, max(3, width / 36)), height: max(1, height - 4)))

            // Draw crisp centered stamp label if region is large enough (auto-fit both height AND width!)
            if width >= 48 && height >= 16 {
                let maxAllowedW = CGFloat(width) - 22.0
                var fontSize = max(9.0, min(CGFloat(height) * 0.42, 18.0))
                let makeLine: (CGFloat) -> (CTLine, CGFloat, CGFloat, CGFloat) = { sz in
                    let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, sz, nil)
                    let attrs: [CFString: Any] = [
                        kCTFontAttributeName: font,
                        kCTForegroundColorAttributeName: porcelain.cgColor
                    ]
                    let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, label as CFString, attrs as CFDictionary)!
                    let l = CTLineCreateWithAttributedString(attrStr)
                    var a: CGFloat = 0, d: CGFloat = 0, ld: CGFloat = 0
                    let w = CGFloat(CTLineGetTypographicBounds(l, &a, &d, &ld))
                    return (l, w, a, d)
                }

                var (line, lineW, ascent, descent) = makeLine(fontSize)
                if lineW > maxAllowedW && lineW > 0 {
                    fontSize = max(7.5, fontSize * (maxAllowedW / lineW))
                    (line, lineW, ascent, descent) = makeLine(fontSize)
                }
                if lineW > maxAllowedW {
                    // Compact fallback label for ultra-narrow boxes
                    let shortLabel = "牛马防窥"
                    let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, max(8.0, min(fontSize, 12.0)), nil)
                    let attrs: [CFString: Any] = [
                        kCTFontAttributeName: font,
                        kCTForegroundColorAttributeName: porcelain.cgColor
                    ]
                    let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, shortLabel as CFString, attrs as CFDictionary)!
                    line = CTLineCreateWithAttributedString(attrStr)
                    var a: CGFloat = 0, d: CGFloat = 0, ld: CGFloat = 0
                    lineW = CGFloat(CTLineGetTypographicBounds(line, &a, &d, &ld))
                    ascent = a; descent = d
                }

                let textX = max(10, (CGFloat(width) - lineW) / 2.0)
                let textY = (CGFloat(height) - (ascent + descent)) / 2.0 + descent
                ctx.textMatrix = .identity
                ctx.textPosition = CGPoint(x: textX, y: textY)
                CTLineDraw(line, ctx)
            }
        }

        var idx = 3
        while idx < output.count {
            output[idx] = 255
            idx += 4
        }
        return output
    }
}
