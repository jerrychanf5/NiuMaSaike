import Foundation
// NiuMaCore public API integration entrypoint.
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import Darwin
import NiuMaCore

@main
struct NiuMaCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let command = args.first else { printUsage(); exit(0) }
        switch command {
        case "redact": await runRedact(args: Array(args.dropFirst()))
        case "scan": await runScan(args: Array(args.dropFirst()))
        case "selftest": runSelfTest()
        case "help", "-h", "--help": printUsage()
        default: fail("未知子命令：\(command)")
        }
    }
    static func printUsage() { print("""
        牛马赛克 (NiuMaSaike) CLI v1.3.0
        USAGE: niumasaike-cli redact --input <in.png> --output <out.png> --rect <x,y,w,h> [OPTIONS]
        OPTIONS: --style <decoy_mosaic|zero_entropy_mosaic|clean_matte|niuma_stamp> --decoy <text> --seed <uint64>
          --halo <0...24> --block <4...32> --no-length-pad --audit-json <path> --format <png|jpeg> --force
          --include-text --full-internal-audit
        """) }
    static func fail(_ message: String, code: Int32 = 2) -> Never { fputs("Error: \(message)\n", stderr); exit(code) }
    static func loadCGImage(from path: String) -> CGImage? { try? SafeImageLoader.loadNormalizedCGImage(from: URL(fileURLWithPath: path), rejectSymlinks: true) }
    static func samePhysicalFile(_ a: URL, _ b: URL) -> Bool { var x = stat(), y = stat(); guard lstat(a.path, &x) == 0, lstat(b.path, &y) == 0 else { return false }; return x.st_dev == y.st_dev && x.st_ino == y.st_ino }
    static func runRedact(args: [String]) async {
        var input: String?, output: String?, rects: [PixelRect] = [], style: RedactionStyle = .decoyMosaic, decoy: String?, seed: UInt64?
        var halo = 5, block = 10, pad = true, auditPath: String?, format: CleanExportFormat = .png, force = false, fullAudit = false
        var i = 0
        func value(_ flag: String) -> String { i += 1; guard i < args.count, !args[i].hasPrefix("--") else { fail("\(flag) 缺少值") }; return args[i] }
        while i < args.count {
            switch args[i] {
            case "--input", "-i": input = value(args[i])
            case "--output", "-o": output = value(args[i])
            case "--rect", "-r": let p = value(args[i]).split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }; guard p.count == 4, p.allSatisfy({ $0.isFinite }), p[0] >= 0, p[1] >= 0, p[2] > 0, p[3] > 0, p[2] <= 16384, p[3] <= 16384 else { fail("非法 --rect") }; rects.append(PixelRect(x: p[0], y: p[1], width: p[2], height: p[3]))
            case "--style", "-s": let v = value(args[i]); guard let s = RedactionStyle(rawValue: v) else { fail("非法 --style：\(v)") }; style = s
            case "--decoy", "--decoy-text": decoy = value(args[i])
            case "--seed": let v = value(args[i]); guard let n = UInt64(v) else { fail("非法 --seed") }; seed = n
            case "--halo": let v = value(args[i]); guard let n = Int(v), (0...24).contains(n) else { fail("非法 --halo") }; halo = n
            case "--block", "--block-size": let v = value(args[i]); guard let n = Int(v), (4...32).contains(n) else { fail("非法 --block") }; block = n
            case "--no-length-pad": pad = false
            case "--audit-json": auditPath = value(args[i])
            case "--format": let v = value(args[i]).lowercased(); guard let f = CleanExportFormat(rawValue: v) else { fail("非法 --format：\(v)") }; format = f
            case "--force": force = true
            case "--full-internal-audit": fullAudit = true
            default: fail("未知参数：\(args[i])")
            }; i += 1
        }
        guard let inPath = input, let outPath = output, !rects.isEmpty else { fail("必须提供 --input、--output 和至少一个 --rect") }
        let inURL = URL(fileURLWithPath: inPath), outURL = URL(fileURLWithPath: outPath); if samePhysicalFile(inURL, outURL) { fail("输入输出为同一物理文件") }
        guard let image = loadCGImage(from: inPath) else { fail("无法安全读取输入图像", code: 1) }
        for r in rects { guard r.x < Double(image.width), r.y < Double(image.height), r.x + r.width > 0, r.y + r.height > 0 else { fail("--rect 与图像无交集") } }
        let config = SideChannelConfig(haloGuardPixels: halo, lengthPaddingEnabled: pad, lengthQuantizeStep: 32, maxRandomJitterPixels: 24, mosaicBlockSize: block, stripAllMetadata: true)
        let regions = rects.enumerated().map { idx, r in RedactionRegion(rect: r, style: style, decoyCategory: .auto, customDecoyText: decoy, renderSeed: seed.map { $0 &+ UInt64(idx) } ?? CSPRNG.randomUInt64()) }
        guard let result = ZeroEntropyRenderer.applyRedactions(to: image, regions: regions, config: config) else { fail("遮罩引擎执行失败", code: 1) }
        do { try CleanImageExporter.writeCleanFile(image: result.image, to: outURL, format: format, allowOverwrite: force) } catch { fail("导出失败：\(error.localizedDescription)", code: 1) }
        guard let data = try? Data(contentsOf: outURL) else { fail("输出文件校验失败", code: 1) }
        let verified = CleanImageExporter.verifyCleanImageData(data, format: format)
        guard verified else { fail("输出文件纯净校验未通过", code: 1) }
        let report = SecurityAuditor.audit(result: result, config: config, exportedDataVerifiedClean: verified)
        if let path = auditPath { do { let payload = fullAudit ? report : report.sanitizedForExternalExport(); try atomicWrite(JSONEncoder.sortedPretty.encode(payload), to: URL(fileURLWithPath: path), force: force) } catch { fail("audit-json 写入失败：\(error.localizedDescription)", code: 1) } }
        print("OK | grade=\(report.securityGrade) | regions=\(report.totalRegions) | output=\(outPath)")
    }
    static func atomicWrite(_ data: Data, to url: URL, force: Bool) throws {
        var st = stat(); if lstat(url.path, &st) == 0 { if (st.st_mode & S_IFMT) == S_IFLNK { throw NSError(domain: "NiuMaCLI", code: 1, userInfo: [NSLocalizedDescriptionKey: "拒绝符号链接"]) }; if !force { throw NSError(domain: "NiuMaCLI", code: 2, userInfo: [NSLocalizedDescriptionKey: "目标已存在，需 --force"]) } }
        if lstat(url.path, &st) == 0, (st.st_mode & S_IFMT) == S_IFDIR { throw NSError(domain: "NiuMaCLI", code: 3) }
        let tmp = url.deletingLastPathComponent().appendingPathComponent(".\(url.lastPathComponent).\(UUID().uuidString).tmp")
        let fd = open(tmp.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600); guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        var openFD = fd; var renamed = false
        defer { if openFD >= 0 { close(openFD) }; if !renamed { unlink(tmp.path) } }
        try data.withUnsafeBytes { raw in
            var offset = 0
            guard let base = raw.baseAddress else { return }
            while offset < raw.count { let n = write(openFD, base.advanced(by: offset), raw.count - offset); guard n > 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }; offset += n }
        }
        guard fsync(openFD) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        close(openFD); openFD = -1
        guard rename(tmp.path, url.path) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }; renamed = true
    }
    static func runScan(args: [String]) async {
        var input: String?, json = false, include = false; var i = 0
        while i < args.count { switch args[i] { case "--input", "-i": i += 1; guard i < args.count, !args[i].hasPrefix("--") else { fail("--input 缺少值") }; input = args[i]; case "--json": json = true; case "--include-text": include = true; default: fail("未知参数：\(args[i])") }; i += 1 }
        guard let path = input, let image = loadCGImage(from: path) else { fail("无法安全读取输入图像", code: 1) }
        do { let blocks = try await VisionSensitiveRadar.scanImage(image); let output = include ? blocks : blocks.map { DetectedTextBlock(id: $0.id, text: mask($0.text), rect: $0.rect, confidence: $0.confidence, sensitiveType: $0.sensitiveType) }; if json { print(String(data: try JSONEncoder.sortedPretty.encode(output), encoding: .utf8) ?? "[]") } else { for b in output { print("[\(b.sensitiveType?.rawValue ?? "普通文本")] \"\(b.text)\" @ (\(Int(b.rect.x)), \(Int(b.rect.y)), \(Int(b.rect.width))x\(Int(b.rect.height)))") } } } catch { fail("OCR 扫描失败：\(error.localizedDescription)", code: 1) }
    }
    static func mask(_ s: String) -> String { guard s.count > 2, let a = s.first, let z = s.last else { return "***" }; return "\(a)\(String(repeating: "*", count: s.count - 2))\(z)" }
    static func runSelfTest() {
        var passed = 0, failed = 0
        func check(_ name: String, _ condition: Bool) { if condition { passed += 1; print("  ✅ PASS | \(name)") } else { failed += 1; print("  ❌ FAIL | \(name)") } }
        func makeTestImage(secret: String, width: Int = 520, height: Int = 180, secondSecretFillRed: Bool = false) -> CGImage? {
            guard width > 0, height > 0, let cs = CGColorSpace(name: CGColorSpace.sRGB), let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.setFillColor(CGColor(gray: 0.86, alpha: 1)); ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.setFillColor(CGColor(gray: 0.72, alpha: 1)); ctx.fill(CGRect(x: 0, y: 120, width: width, height: 60))
            if secondSecretFillRed { ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1)); ctx.fill(CGRect(x: 75, y: 34, width: 300, height: 22)) }
            let font = CTFontCreateUIFontForLanguage(.system, 18, nil) ?? CTFontCreateWithName("PingFangSC-Regular" as CFString, 18, nil)
            let attrs: [CFString: Any] = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: 0.1, alpha: 1)]
            guard let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, secret as CFString, attrs as CFDictionary) else { return nil }
            let line = CTLineCreateWithAttributedString(attrStr)
            ctx.textPosition = CGPoint(x: 75, y: 42); CTLineDraw(line, ctx)
            return ctx.makeImage()
        }
        let box = PixelRect(x: 70, y: 115, width: 320, height: 42)
        let cfg = SideChannelConfig(haloGuardPixels: 5, lengthPaddingEnabled: true, lengthQuantizeStep: 32, maxRandomJitterPixels: 24, mosaicBlockSize: 10, stripAllMetadata: true)
        let imgA = makeTestImage(secret: "包钢股份 3720.00"), imgB = makeTestImage(secret: "贵州茅台 99880.00"), imgC = makeTestImage(secret: "一")
        let rawA = imgA.flatMap(RGBAImageBuffer.init(cgImage:)), rawB = imgB.flatMap(RGBAImageBuffer.init(cgImage:)), rawC = imgC.flatMap(RGBAImageBuffer.init(cgImage:))
        if let rawA, let rawB, let rawC { check("输入秘密像素确实不同", rawA.bytes != rawB.bytes && rawA.bytes != rawC.bytes && rawB.bytes != rawC.bytes) } else { check("输入秘密像素确实不同", false) }
        let styles: [RedactionStyle] = [.decoyMosaic, .zeroEntropyMosaic, .cleanMatte, .niumaStamp]
        var baselineResult: RedactionResult?
        for style in styles {
            let region = RedactionRegion(rect: box, style: style, decoyCategory: .niumaRoast, customDecoyText: "别扒了 AI，歇会儿吧你", renderSeed: 0xCAFE_BABE_2026_1217)
            let results = [imgA, imgB, imgC].compactMap { image in image.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [region], config: cfg) } }
            check("\(style) 跨秘密字节一致", results.count == 3 && results.dropFirst().allSatisfy { $0.redactedBuffer.bytes == results[0].redactedBuffer.bytes })
            let clean = results.first.flatMap { CleanImageExporter.encodeCleanData(from: $0.image, format: .png) }
            check("\(style) PNG纯净", clean.map { CleanImageExporter.inspectPNGAncillaryChunks($0).isEmpty && CleanImageExporter.verifyCleanImageData($0, format: .png) } ?? false)
            if style == .cleanMatte { baselineResult = results.first }
        }
        let tight = PixelRect(x: 70, y: 120, width: 37, height: 20)
        let padded = RedactionRegion(rect: tight, style: .cleanMatte, renderSeed: 9)
        let paddedResult = imgA.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [padded], config: cfg) }
        if let rec = paddedResult?.records.first { check("反长度量化加宽", rec.widthPaddingAdded > 0 && rec.effectiveRect.width > tight.width + Double(cfg.haloGuardPixels * 2)) } else { check("反长度量化加宽", false) }
        let rect = PixelRect(x: 20, y: 20, width: 20, height: 20)
        let cornerBytes: [UInt8] = (0..<(64 * 64)).flatMap { idx -> [UInt8] in let x = idx % 64, y = idx / 64; let dark = ((y == 18 || y == 41) && (18...41).contains(x)) || ((x == 18 || x == 41) && (18...41).contains(y)) || ((x == 19 || x == 40) && (y == 19 || y == 40)); let v: UInt8 = dark ? 15 : 230; return [v, v, v, 255] }
        let cornerBuf = RGBAImageBuffer(width: 64, height: 64, bytes: cornerBytes)
        let bleed = SideChannelDefense.detectEdgeBleed(in: cornerBuf, aroundRect: rect, backgroundColor: RGBColor(r: 230, g: 230, b: 230)); check("2px角点边缘笔画", bleed.detected && bleed.contrastRatio > 0.14)
        let top = RedactionRegion(rect: PixelRect(x: 70, y: 90, width: 320, height: 30), style: .zeroEntropyMosaic, renderSeed: 77)
        let bottom = RedactionRegion(rect: PixelRect(x: 70, y: 120, width: 320, height: 30), style: .zeroEntropyMosaic, renderSeed: 78)
        let normal = makeTestImage(secret: "normal"), red = makeTestImage(secret: "normal", secondSecretFillRed: true)
        let n = normal.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [top, bottom], config: cfg) }, r = red.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [top, bottom], config: cfg) }
        let sameTop = n?.redactedBuffer.bytes == r?.redactedBuffer.bytes
        check("相邻双遮罩零串色", sameTop)
        if let ra = baselineResult ?? resultsFor(imgA: imgA, region: RedactionRegion(rect: box, style: .cleanMatte, renderSeed: 1), config: cfg) {
            let jpg = CleanImageExporter.encodeCleanData(from: ra.image, format: .jpeg)
            check("JPEG零APP/COM", jpg.map { CleanImageExporter.inspectJPEGMetadataSegments($0).isEmpty && CleanImageExporter.verifyCleanImageData($0, format: .jpeg) } ?? false)
            var tampered = CleanImageExporter.encodeCleanData(from: ra.image, format: .png) ?? Data(); tampered.append(contentsOf: [1,2,3,4]); check("PNG尾随字节拦截", !CleanImageExporter.verifyCleanImageData(tampered, format: .png))
            check("遥测不透明且无覆盖", ra.telemetry.allOpaqueAlphaVerified && ra.telemetry.unoverwrittenPixelCount == 0)
            let report = SecurityAuditor.audit(result: ra, config: cfg).sanitizedForExternalExport(); check("外部审计脱敏", report.records.allSatisfy { $0.widthPaddingAdded == 0 && $0.plantedDecoyText == nil })
        }
        let padReg = RedactionRegion(rect: box, style: .cleanMatte, renderSeed: 1); check("审计不含seed", String(data: (try? JSONEncoder().encode(padReg)) ?? Data(), encoding: .utf8)?.contains("renderSeed") == false)
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        do {
            try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let target = tempDir.appendingPathComponent("target.txt"), link = tempDir.appendingPathComponent("ln.png")
            try Data([1]).write(to: target); try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
            guard let sample = imgA else { check("拒绝符号链接", false); check("拒绝覆盖既有文件", false); return }
            do { try CleanImageExporter.writeCleanFile(image: sample, to: link); check("拒绝符号链接", false) } catch { check("拒绝符号链接", true) }
            do { try CleanImageExporter.writeCleanFile(image: sample, to: target, allowOverwrite: false); check("拒绝覆盖既有文件", false) } catch { check("拒绝覆盖既有文件", true) }
            let cleanOK = tempDir.appendingPathComponent("clean_ok.png")
            do {
                try Data([1, 2, 3]).write(to: cleanOK)
                let attr = Array("user.niuma.test".utf8)
                _ = attr.withUnsafeBytes { setxattr(cleanOK.path, "user.niuma.test", $0.baseAddress, attr.count, 0, 0) }
                try CleanImageExporter.writeCleanFile(image: sample, to: cleanOK, format: .png, allowOverwrite: true)
                let cleanData = try Data(contentsOf: cleanOK)
                let clean = CleanImageExporter.verifyCleanImageData(cleanData, format: .png)
                let xsize = getxattr(cleanOK.path, "user.niuma.test", nil, 0, 0, 0)
                check("正向纯净落盘与xattr清理", clean && xsize < 0 && (errno == ENOATTR || errno == ENODATA))
            } catch { check("正向纯净落盘与xattr清理", false) }
            try? FileManager.default.removeItem(at: tempDir)
        } catch { check("拒绝符号链接", false); check("拒绝覆盖既有文件", false) }
        if let img120x60 = makeTestImage(secret: "x", width: 120, height: 60), let destData = NSMutableData() as NSMutableData?, let dest = CGImageDestinationCreateWithData(destData, UTType.tiff.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, img120x60, [kCGImagePropertyOrientation: 6] as CFDictionary); _ = CGImageDestinationFinalize(dest)
            do { let normalized = try SafeImageLoader.loadNormalizedCGImage(from: destData as Data); check("EXIF Orientation烘焙", normalized.width == 60 && normalized.height == 120) } catch { check("EXIF Orientation烘焙", false) }
        } else { check("EXIF Orientation烘焙", false) }
        let leakRegion = RedactionRegion(rect: PixelRect(x: 40, y: 200, width: 100, height: 30), style: .cleanMatte, renderSeed: 1)
        let leakBlocks = [DetectedTextBlock(text: "123", rect: PixelRect(x: 140, y: 200, width: 70, height: 30), confidence: 1, sensitiveType: .money), DetectedTextBlock(text: "456", rect: PixelRect(x: 42, y: 238, width: 90, height: 30), confidence: 1, sensitiveType: .money)]
        check("紧贴同行同列关系泄漏", VisionSensitiveRadar.detectRelationalLeaks(detectedBlocks: leakBlocks, redactionRegions: [leakRegion]).count == 2)
        let auto1 = RedactionRegion(rect: box, style: .decoyMosaic, decoyCategory: .auto, renderSeed: 3, detectedTag: "证券/代码"), auto2 = RedactionRegion(rect: box, style: .decoyMosaic, decoyCategory: .auto, renderSeed: 3, detectedTag: "地址信息")
        let a1 = imgA.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [auto1], config: cfg) }, a2 = imgA.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [auto2], config: cfg) }; check("零语义熵忽略detectedTag", a1?.redactedBuffer.bytes == a2?.redactedBuffer.bytes)
        let phone = RedactionRegion(rect: box, style: .decoyMosaic, customDecoyText: "13812345678", renderSeed: 3), phoneResult = imgA.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [phone], config: cfg) }; check("自定义诱饵防真手机号", phoneResult?.records.first?.plantedDecoyText != "13812345678")
        var g = SeededGenerator(seed: 7); _ = g.nextInt(in: Int.min...Int.max); check("极端随机数", true); check("非法几何归零", PixelRect(x: .nan, y: .infinity, width: -9, height: .nan).width == 0); check("非法buffer", RGBAImageBuffer(validatingWidth: -1, height: 0, bytes: []) == nil); check("非法patch", ZeroEntropyRenderer.synthesizePatch(width: -5, height: 2, palette: PerimeterPalette(backgroundColor: RGBColor(r: 240, g: 240, b: 240)), style: .cleanMatte, decoyText: nil, stampLabel: nil, blockSize: 10, rng: &g).isEmpty)
        if let png = imgA.flatMap({ CleanImageExporter.encodeCleanData(from: $0, format: .png) }) { do { _ = try SafeImageLoader.loadNormalizedCGImage(from: png, maxTotalPixels: 100); check("SafeImageLoader超限", false) } catch SafeImageLoaderError.pixelLimitExceeded { check("SafeImageLoader超限", true) } catch { check("SafeImageLoader超限", false) } }
        check("手机号识别", VisionSensitiveRadar.classifySensitiveText("+86 138 1234 5678") == .phone); check("全角手机号识别", VisionSensitiveRadar.classifySensitiveText("１３８１２３４５６７８") == .phone); check("身份证校验码", VisionSensitiveRadar.classifySensitiveText("11010519491231002X") == .idCard); check("身份证篡改拒绝", VisionSensitiveRadar.classifySensitiveText("110105194912310021") != .idCard)
        print("\nSummary: \(passed) passed, \(failed) failed"); exit(failed == 0 ? 0 : 1)
    }
    static func resultsFor(imgA: CGImage?, region: RedactionRegion, config: SideChannelConfig) -> RedactionResult? { imgA.flatMap { ZeroEntropyRenderer.applyRedactions(to: $0, regions: [region], config: config) } }
}
private extension JSONEncoder { static var sortedPretty: JSONEncoder { let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]; return e } }
