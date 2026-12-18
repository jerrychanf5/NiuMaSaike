import Foundation
import CoreGraphics
import ImageIO
import Darwin

public enum SafeImageLoaderError: LocalizedError, Sendable, Equatable {
    case invalidFile, fileTooLarge, invalidDimensions, pixelLimitExceeded, decodeFailed, symlinkRejected
    public var errorDescription: String? { "安全图像加载失败: \(self)" }
}

public enum SafeImageLoader {
    public static func loadNormalizedCGImage(from url: URL, maxFileBytes: Int = 100_000_000, maxDimension: Int = 16_384, maxTotalPixels: Int = 64_000_000, rejectSymlinks: Bool = false) throws -> CGImage {
        var st = stat()
        if lstat(url.path, &st) != 0 { throw SafeImageLoaderError.invalidFile }
        if rejectSymlinks && ((st.st_mode & S_IFMT) == S_IFLNK || (st.st_mode & S_IFMT) != S_IFREG) { throw SafeImageLoaderError.symlinkRejected }
        guard st.st_size >= 0, st.st_size <= Int64(maxFileBytes) else { throw SafeImageLoaderError.fileTooLarge }
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        return try loadNormalizedCGImage(from: data, maxFileBytes: maxFileBytes, maxDimension: maxDimension, maxTotalPixels: maxTotalPixels)
    }
    public static func loadNormalizedCGImage(from data: Data, maxFileBytes: Int = 100_000_000, maxDimension: Int = 16_384, maxTotalPixels: Int = 64_000_000) throws -> CGImage {
        guard data.count <= maxFileBytes else { throw SafeImageLoaderError.fileTooLarge }
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as NSDictionary? else { throw SafeImageLoaderError.decodeFailed }
        let w = props[kCGImagePropertyPixelWidth] as? Int ?? 0, h = props[kCGImagePropertyPixelHeight] as? Int ?? 0
        let (pixels, overflow) = w.multipliedReportingOverflow(by: h)
        guard w > 0, h > 0, w <= maxDimension, h <= maxDimension else { throw SafeImageLoaderError.invalidDimensions }
        guard !overflow, pixels <= maxTotalPixels else { throw SafeImageLoaderError.pixelLimitExceeded }
        guard let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { throw SafeImageLoaderError.decodeFailed }
        let orientation = (props[kCGImagePropertyOrientation] as? UInt32).flatMap(CGImagePropertyOrientation.init(rawValue:)) ?? .up
        return try bake(image, orientation: orientation)
    }
    private static func bake(_ image: CGImage, orientation: CGImagePropertyOrientation) throws -> CGImage {
        guard orientation != .up else { return image }
        let swap = orientation == .left || orientation == .leftMirrored || orientation == .right || orientation == .rightMirrored
        let w = swap ? image.height : image.width, h = swap ? image.width : image.height
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB), let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw SafeImageLoaderError.decodeFailed }
        var t = CGAffineTransform.identity
        switch orientation { case .upMirrored: t = t.translatedBy(x: CGFloat(w), y: 0).scaledBy(x: -1, y: 1); case .down: t = t.translatedBy(x: CGFloat(w), y: CGFloat(h)).rotated(by: .pi); case .downMirrored: t = t.translatedBy(x: 0, y: CGFloat(h)).scaledBy(x: 1, y: -1); case .leftMirrored: t = t.translatedBy(x: CGFloat(h), y: CGFloat(w)).rotated(by: .pi/2).scaledBy(x: -1, y: 1); case .right: t = t.translatedBy(x: CGFloat(h), y: 0).rotated(by: .pi/2); case .rightMirrored: t = t.scaledBy(x: -1, y: 1).translatedBy(x: 0, y: CGFloat(w)).rotated(by: -.pi/2); case .left: t = t.translatedBy(x: 0, y: CGFloat(w)).rotated(by: -.pi/2); default: break }
        ctx.concatenate(t); ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height)); guard let out = ctx.makeImage() else { throw SafeImageLoaderError.decodeFailed }; return out
    }
}
