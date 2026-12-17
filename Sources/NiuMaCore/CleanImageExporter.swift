import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import Darwin

/// Supported clean export image formats.
public enum CleanExportFormat: String, CaseIterable, Sendable {
    case png
    case jpeg
}

/// Re-encodes redacted images from a brand-new flat RGB/RGBA pixel buffer so that ZERO metadata survives:
/// - No EXIF / TIFF / GPS / MakerNote
/// - No PNG tEXt / iTXt / zTXt / eXIf / thumbnail chunks
/// - No non-flattened annotation layers or Acropalypse trailing bytes
/// - Strips macOS extended attributes (xattrs like `com.apple.metadata:kMDItemIsScreenCapture`) on disk write
public enum CleanImageExporter {
    /// Encodes a CGImage into a 100% metadata-free flat PNG or JPEG `Data`.
    public static func encodeCleanData(
        from image: CGImage,
        format: CleanExportFormat = .png,
        jpegQuality: Double = 0.92
    ) -> Data? {
        // Always rebuild through a pristine sRGB flat bitmap so no hidden source ICC/CGImage metadata carries over
        guard let flatBuffer = RGBAImageBuffer(cgImage: image),
              let pristineImage = flatBuffer.makeCGImage() else {
            return nil
        }

        let mutableData = NSMutableData()
        let utType: CFString = (format == .png) ? UTType.png.identifier as CFString : UTType.jpeg.identifier as CFString
        guard let destination = CGImageDestinationCreateWithData(mutableData, utType, 1, nil) else {
            return nil
        }

        var properties: [CFString: Any] = [
            kCGImagePropertyHasAlpha: false
        ]
        if format == .jpeg {
            properties[kCGImageDestinationLossyCompressionQuality] = max(0.5, min(1.0, jpegQuality))
        }

        CGImageDestinationAddImage(destination, pristineImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return nil }

        let rawData = mutableData as Data
        if format == .png {
            // Defense-in-depth: strictly filter out any ancillary PNG chunks (keep only critical IHDR/IDAT/IEND + sRGB)
            return stripAncillaryPNGChunks(rawData)
        }
        return rawData
    }

    /// Writes clean image bytes to disk and removes all macOS extended attributes (`xattr`).
    public static func writeCleanFile(
        image: CGImage,
        to url: URL,
        format: CleanExportFormat = .png,
        jpegQuality: Double = 0.92
    ) throws {
        guard let data = encodeCleanData(from: image, format: format, jpegQuality: jpegQuality) else {
            throw NSError(domain: "NiuMaSaike.CleanImageExporter", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "无法编码纯净位图数据"
            ])
        }
        try data.write(to: url, options: .atomic)
        stripExtendedAttributes(at: url)
    }

    /// Strips every non-critical PNG chunk except `IHDR`, `PLTE`, `IDAT`, `IEND` so zero text/exif/time/software metadata exists.
    public static func stripAncillaryPNGChunks(_ pngData: Data) -> Data {
        let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
        guard pngData.count > 8, Array(pngData.prefix(8)) == pngSignature else {
            return pngData
        }

        let allowedTypes: Set<String> = ["IHDR", "PLTE", "IDAT", "IEND"]
        var cleaned = Data(pngSignature)
        var offset = 8

        while offset + 12 <= pngData.count {
            let length = pngData.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
                let b0 = UInt32(ptr[offset]) << 24
                let b1 = UInt32(ptr[offset + 1]) << 16
                let b2 = UInt32(ptr[offset + 2]) << 8
                let b3 = UInt32(ptr[offset + 3])
                return b0 | b1 | b2 | b3
            }
            let totalChunkSize = 12 + Int(length)
            guard offset + totalChunkSize <= pngData.count else { break }

            let typeBytes = pngData.subdata(in: (offset + 4)..<(offset + 8))
            let typeStr = String(data: typeBytes, encoding: .ascii) ?? ""

            if allowedTypes.contains(typeStr) {
                cleaned.append(pngData.subdata(in: offset..<(offset + totalChunkSize)))
            }
            offset += totalChunkSize
            if typeStr == "IEND" { break }
        }
        return cleaned
    }

    /// Inspects PNG data and returns any ancillary/metadata chunk names found (should be empty for clean files!).
    public static func inspectPNGAncillaryChunks(_ pngData: Data) -> [String] {
        let pngSignature: [UInt8] = [137, 80, 78, 71, 13, 10, 26, 10]
        guard pngData.count > 8, Array(pngData.prefix(8)) == pngSignature else { return [] }
        let critical: Set<String> = ["IHDR", "PLTE", "IDAT", "IEND"]
        var found: [String] = []
        var offset = 8

        while offset + 12 <= pngData.count {
            let length = pngData.withUnsafeBytes { (ptr: UnsafeRawBufferPointer) -> UInt32 in
                (UInt32(ptr[offset]) << 24)
                | (UInt32(ptr[offset + 1]) << 16)
                | (UInt32(ptr[offset + 2]) << 8)
                | UInt32(ptr[offset + 3])
            }
            let totalChunkSize = 12 + Int(length)
            guard offset + totalChunkSize <= pngData.count else { break }
            let typeBytes = pngData.subdata(in: (offset + 4)..<(offset + 8))
            let typeStr = String(data: typeBytes, encoding: .ascii) ?? ""
            if !critical.contains(typeStr) {
                found.append(typeStr)
            }
            offset += totalChunkSize
            if typeStr == "IEND" { break }
        }
        return found
    }

    /// Removes all macOS extended attributes from a file on disk.
    public static func stripExtendedAttributes(at url: URL) {
        let path = url.path
        let listSize = listxattr(path, nil, 0, 0)
        guard listSize > 0 else { return }
        var nameBuf = [CChar](repeating: 0, count: listSize)
        let actualSize = listxattr(path, &nameBuf, listSize, 0)
        guard actualSize > 0 else { return }

        var cursor = 0
        while cursor < actualSize {
            let remaining = nameBuf[cursor..<actualSize]
            if let nullIndex = remaining.firstIndex(of: 0) {
                let slice = Array(nameBuf[cursor...nullIndex])
                slice.withUnsafeBufferPointer { ptr in
                    if let base = ptr.baseAddress {
                        _ = removexattr(path, base, 0)
                    }
                }
                cursor = nullIndex + 1
            } else {
                break
            }
        }
    }
}
