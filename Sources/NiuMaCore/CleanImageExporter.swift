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
        jpegQuality: Double = 0.92,
        stripMetadata: Bool = true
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
            return stripMetadata ? stripAncillaryPNGChunksVerified(rawData) : rawData
        }
        return stripMetadata ? stripJPEGMetadataSegments(rawData) : rawData
    }

    /// Writes clean image bytes to disk and removes all macOS extended attributes (`xattr`).
    public static func writeCleanFile(
        image: CGImage,
        to url: URL,
        format: CleanExportFormat = .png,
        jpegQuality: Double = 0.92,
        stripMetadata: Bool = true,
        allowOverwrite: Bool = true
    ) throws {
        guard let data = encodeCleanData(from: image, format: format, jpegQuality: jpegQuality, stripMetadata: stripMetadata) else {
            throw NSError(domain: "NiuMaSaike.CleanImageExporter", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "无法编码纯净位图数据"
            ])
        }
        try writeCleanData(data, to: url, stripMetadata: stripMetadata, allowOverwrite: allowOverwrite)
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

    public static func stripAncillaryPNGChunksVerified(_ data: Data) -> Data? {
        let sig = Data([137,80,78,71,13,10,26,10]); guard data.starts(with: sig) else { return nil }
        var out = sig, p = 8, seenIHDR = false, seenIDAT = false, ended = false
        while p + 12 <= data.count {
            let n = Int(UInt32(data[p])<<24 | UInt32(data[p+1])<<16 | UInt32(data[p+2])<<8 | UInt32(data[p+3])); guard n >= 0, p + 12 + n <= data.count else { return nil }
            let type = data.subdata(in: p+4..<p+8), payload = data.subdata(in: p+8..<p+8+n); let crc = UInt32(data[p+8+n])<<24 | UInt32(data[p+9+n])<<16 | UInt32(data[p+10+n])<<8 | UInt32(data[p+11+n])
            guard crc32(type + payload) == crc else { return nil }; let name = String(data:type,encoding:.ascii) ?? ""
            if name == "IHDR" { guard !seenIHDR, n == 13 else { return nil }; seenIHDR = true; out.append(data.subdata(in:p..<p+12+n)) }
            else if name == "IDAT" { guard seenIHDR else { return nil }; seenIDAT = true; out.append(data.subdata(in:p..<p+12+n)) }
            else if name == "PLTE" { out.append(data.subdata(in:p..<p+12+n)) }
            else if name == "IEND" { guard seenIHDR, seenIDAT, n == 0, p+12 == data.count else { return nil }; out.append(data.subdata(in:p..<p+12)); ended = true; break }
            p += 12+n
        }
        return ended ? out : nil
    }
    public static func stripJPEGMetadataSegments(_ data: Data) -> Data? {
        guard data.count >= 4, data[0] == 0xFF, data[1] == 0xD8 else { return nil }
        var out = Data([0xFF, 0xD8]), p = 2
        func standalone(_ m: UInt8) -> Bool { m == 0xD8 || m == 0xD9 || m == 0x01 || (0xD0...0xD7).contains(m) }
        while p < data.count {
            guard data[p] == 0xFF else { return nil }
            while p < data.count && data[p] == 0xFF { p += 1 }
            guard p < data.count else { return nil }
            let marker = data[p]; p += 1
            if marker == 0xD9 { guard p == data.count else { return nil }; out.append(contentsOf: [0xFF, 0xD9]); return out }
            if standalone(marker) { out.append(contentsOf: [0xFF, marker]); continue }
            guard p + 2 <= data.count else { return nil }
            let segLen = Int(data[p]) << 8 | Int(data[p + 1]); guard segLen >= 2, p + segLen <= data.count else { return nil }
            let start = p - 2, end = p + segLen
            if marker != 0xDA && !(0xE0...0xEF).contains(marker) && marker != 0xFE { out.append(data.subdata(in: start..<end)) }
            if marker == 0xDA {
                out.append(data.subdata(in: start..<end)); p = end
                while p < data.count {
                    if data[p] != 0xFF { out.append(data[p]); p += 1; continue }
                    let markerStart = p
                    while p < data.count && data[p] == 0xFF { p += 1 }
                    guard p < data.count else { return nil }
                    let b = data[p]
                    if b == 0x00 || (0xD0...0xD7).contains(b) { out.append(contentsOf: [0xFF, b]); p += 1; continue }
                    if b == 0xD9 { guard p + 1 == data.count else { return nil }; out.append(contentsOf: [0xFF, 0xD9]); p += 1; break }
                    p = markerStart
                    break
                }
                if p >= data.count { guard let src = CGImageSourceCreateWithData(out as CFData, nil), CGImageSourceCreateImageAtIndex(src, 0, nil) != nil else { return nil }; return out }
                continue
            }
            p = end
        }
        return nil
    }
    public static func inspectJPEGMetadataSegments(_ data: Data) -> [UInt8] {
        guard data.count >= 2, data[0] == 0xFF, data[1] == 0xD8 else { return [] }
        var found: [UInt8] = [], p = 2
        while p < data.count {
            guard data[p] == 0xFF else { return found }
            while p < data.count && data[p] == 0xFF { p += 1 }; guard p < data.count else { return found }
            let marker = data[p]; p += 1
            if marker == 0xD9 { return p == data.count ? found : found }
            if marker == 0xDA {
                guard p + 2 <= data.count else { return found }
                let n = Int(data[p]) << 8 | Int(data[p + 1]); guard n >= 2, p + n <= data.count else { return found }; p += n
                while p < data.count {
                    if data[p] != 0xFF { p += 1; continue }
                    while p < data.count && data[p] == 0xFF { p += 1 }
                    guard p < data.count else { return found }
                    let b = data[p]
                    if b == 0x00 || (0xD0...0xD7).contains(b) { p += 1; continue }
                    if b == 0xD9 { p += 1; break }
                    break
                }
                continue
            }
            if marker == 0xD8 || marker == 0x01 || (0xD0...0xD7).contains(marker) { continue }
            guard p + 2 <= data.count else { return found }
            let n = Int(data[p]) << 8 | Int(data[p + 1]); guard n >= 2, p + n <= data.count else { return found }
            if (0xE0...0xEF).contains(marker) || marker == 0xFE { found.append(marker) }
            p += n
        }
        return found
    }
    public static func verifyCleanImageData(_ data: Data, format: CleanExportFormat) -> Bool {
        switch format {
        case .png:
            guard let stripped = stripAncillaryPNGChunksVerified(data), stripped == data, inspectPNGAncillaryChunks(data).isEmpty else { return false }
        case .jpeg:
            guard data.count >= 4, data[0] == 0xFF, data[1] == 0xD8, data[data.count - 2] == 0xFF, data[data.count - 1] == 0xD9, inspectJPEGMetadataSegments(data).isEmpty else { return false }
        }
        guard let src = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceCreateImageAtIndex(src, 0, nil) != nil else { return false }
        return true
    }
    private static func crc32(_ data: Data) -> UInt32 { var c: UInt32 = 0xffffffff; for b in data { c ^= UInt32(b); for _ in 0..<8 { c = (c & 1) != 0 ? ((c >> 1) ^ 0xEDB88320) : (c >> 1) } }; return ~c }

    private static func writeCleanData(_ data: Data, to url: URL, stripMetadata: Bool, allowOverwrite: Bool) throws {
        var st = stat()
        if lstat(url.path, &st) == 0 {
            let kind = st.st_mode & S_IFMT
            if kind == S_IFLNK || kind == S_IFDIR { throw NSError(domain: "CleanImageExporter", code: 3) }
            if !allowOverwrite { throw NSError(domain: "CleanImageExporter", code: 2) }
        }
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".niumasaike-tmp-\(UUID().uuidString)")
        let fd = open(tmp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o644)
        guard fd >= 0 else { throw NSError(domain: "CleanImageExporter", code: 4) }
        var openFD = fd
        var success = false
        defer { if openFD >= 0 { close(openFD) }; if !success { unlink(tmp.path) } }
        try data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var off = 0
            while off < raw.count { let n = Darwin.write(fd, base.advanced(by: off), raw.count - off); if n <= 0 { throw NSError(domain: "CleanImageExporter", code: 5) }; off += n }
        }
        if stripMetadata {
            func xattrNames() throws -> [String] {
                let size = flistxattr(fd, nil, 0, 0)
                if size < 0 { if errno == ENOTSUP || errno == ENOATTR { return [] }; throw NSError(domain: "CleanImageExporter", code: 6) }
                if size == 0 { return [] }
                var buf = [CChar](repeating: 0, count: size)
                let actual = flistxattr(fd, &buf, size, 0)
                if actual < 0 { throw NSError(domain: "CleanImageExporter", code: 7) }
                var names: [String] = []; var i = 0
                while i < actual { let start = i; while i < actual && buf[i] != 0 { i += 1 }; if i > start { names.append(String(decoding: buf[start..<i].map { UInt8(bitPattern: $0) }, as: UTF8.self)) }; i += 1 }
                return names
            }
            let protected: Set<String> = ["com.apple.provenance", "com.apple.macl"]
            for name in try xattrNames() { _ = fremovexattr(fd, name, 0) }
            let remaining = try xattrNames()
            if remaining.contains(where: { !protected.contains($0) }) { throw NSError(domain: "CleanImageExporter", code: 8) }
        }
        guard fsync(fd) == 0 else { throw NSError(domain: "CleanImageExporter", code: 9) }
        let fdToClose = openFD; openFD = -1
        guard close(fdToClose) == 0 else { throw NSError(domain: "CleanImageExporter", code: 10) }
        var check = stat(); if lstat(url.path, &check) == 0 { let kind = check.st_mode & S_IFMT; if kind == S_IFLNK || kind == S_IFDIR { throw NSError(domain: "CleanImageExporter", code: 11) } }
        guard rename(tmp.path, url.path) == 0 else { throw NSError(domain: "CleanImageExporter", code: 12) }
        success = true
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
