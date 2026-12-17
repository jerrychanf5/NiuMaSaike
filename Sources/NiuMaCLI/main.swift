import Foundation
import CoreGraphics
import CoreText
import ImageIO
import NiuMaCore

/// Headless CLI for 牛马赛克 (NiuMaSaike) — shares the exact `NiuMaCore` engine as the macOS App.
/// Used for automation, CI verification, and open-source adversarial zero-leakage proof tests.
@main
struct NiuMaCLI {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let subcommand = args.first else {
            printUsage()
            exit(0)
        }

        switch subcommand {
        case "redact":
            await runRedact(args: Array(args.dropFirst()))
        case "scan":
            await runScan(args: Array(args.dropFirst()))
        case "selftest":
            runSelfTest()
        case "help", "-h", "--help":
            printUsage()
        default:
            fputs("Unknown subcommand: \(subcommand)\n", stderr)
            printUsage()
            exit(1)
        }
    }

    static func printUsage() {
        let usage = """
        牛马赛克 (NiuMaSaike) CLI v1.0.0 — Zero-Source-Entropy Image Redaction Engine

        USAGE:
          niumasaike-cli redact --input <in.png> --output <out.png> --rect <x,y,w,h> [OPTIONS]
          niumasaike-cli scan   --input <in.png> [--json]
          niumasaike-cli selftest

        OPTIONS (redact):
          --rect <x,y,w,h>      Redaction box in top-left pixel coords (may be repeated)
          --style <style>       decoy_mosaic | zero_entropy_mosaic | clean_matte | niuma_stamp (default: decoy_mosaic)
          --decoy <text>        Explicit decoy phrase for decoy_mosaic mode
          --seed <uint64>       Optional fixed CSPRNG seed (for deterministic proof benchmarks)
          --halo <px>           Halo guard expansion in pixels (default: 5)
          --block <px>          Mosaic block size in pixels (default: 10)
          --no-length-pad       Disable anti-length quantization padding
          --audit-json <path>   Write JSON SecurityAuditReport to path
          --format <png|jpeg>   Clean export format (default: png)
        """
        print(usage)
    }

    static func loadCGImage(from path: String) -> CGImage? {
        let url = URL(fileURLWithPath: path)
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    static func runRedact(args: [String]) async {
        var inputPath: String?
        var outputPath: String?
        var rects: [PixelRect] = []
        var style: RedactionStyle = .decoyMosaic
        var decoyText: String?
        var seed: UInt64?
        var halo = 5
        var blockSize = 10
        var lengthPad = true
        var auditJsonPath: String?
        var format: CleanExportFormat = .png

        var i = 0
        while i < args.count {
            let flag = args[i]
            switch flag {
            case "--input", "-i":
                i += 1; if i < args.count { inputPath = args[i] }
            case "--output", "-o":
                i += 1; if i < args.count { outputPath = args[i] }
            case "--rect", "-r":
                i += 1
                if i < args.count {
                    let parts = args[i].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                    if parts.count == 4 {
                        rects.append(PixelRect(x: parts[0], y: parts[1], width: parts[2], height: parts[3]))
                    }
                }
            case "--style", "-s":
                i += 1
                if i < args.count, let parsed = RedactionStyle(rawValue: args[i]) {
                    style = parsed
                }
            case "--decoy", "--decoy-text":
                i += 1; if i < args.count { decoyText = args[i] }
            case "--seed":
                i += 1; if i < args.count { seed = UInt64(args[i]) }
            case "--halo":
                i += 1; if i < args.count, let v = Int(args[i]) { halo = v }
            case "--block", "--block-size":
                i += 1; if i < args.count, let v = Int(args[i]) { blockSize = v }
            case "--no-length-pad":
                lengthPad = false
            case "--audit-json":
                i += 1; if i < args.count { auditJsonPath = args[i] }
            case "--format":
                i += 1; if i < args.count, let f = CleanExportFormat(rawValue: args[i].lowercased()) { format = f }
            default:
                break
            }
            i += 1
        }

        guard let inPath = inputPath, let outPath = outputPath, !rects.isEmpty else {
            fputs("Error: --input, --output, and at least one --rect are required.\n", stderr)
            exit(1)
        }
        guard let cgImage = loadCGImage(from: inPath) else {
            fputs("Error: failed to load image at \(inPath)\n", stderr)
            exit(1)
        }

        let config = SideChannelConfig(
            haloGuardPixels: halo,
            lengthPaddingEnabled: lengthPad,
            lengthQuantizeStep: 32,
            maxRandomJitterPixels: 24,
            mosaicBlockSize: blockSize,
            stripAllMetadata: true
        )

        let regions = rects.enumerated().map { idx, rect -> RedactionRegion in
            let regionSeed = seed.map { $0 &+ UInt64(idx) } ?? CSPRNG.randomUInt64()
            return RedactionRegion(
                rect: rect,
                style: style,
                decoyCategory: .auto,
                customDecoyText: decoyText,
                renderSeed: regionSeed
            )
        }

        guard let result = ZeroEntropyRenderer.applyRedactions(to: cgImage, regions: regions, config: config) else {
            fputs("Error: redaction engine failed.\n", stderr)
            exit(1)
        }

        let outURL = URL(fileURLWithPath: outPath)
        do {
            try CleanImageExporter.writeCleanFile(image: result.image, to: outURL, format: format)
        } catch {
            fputs("Error: failed to export clean image: \(error.localizedDescription)\n", stderr)
            exit(1)
        }

        let report = SecurityAuditor.audit(result: result, config: config)
        if let auditPath = auditJsonPath {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            if let data = try? encoder.encode(report) {
                try? data.write(to: URL(fileURLWithPath: auditPath))
            }
        }

        print("OK | grade=\(report.securityGrade) | regions=\(report.totalRegions) | survival=\(report.originalPixelSurvivalPercent)% | MI=\(report.mutualInformationBits) bits | output=\(outPath)")
    }

    static func runScan(args: [String]) async {
        var inputPath: String?
        var asJSON = false
        var i = 0
        while i < args.count {
            if args[i] == "--input" || args[i] == "-i" {
                i += 1; if i < args.count { inputPath = args[i] }
            } else if args[i] == "--json" {
                asJSON = true
            }
            i += 1
        }
        guard let inPath = inputPath, let cgImage = loadCGImage(from: inPath) else {
            fputs("Error: valid --input image required.\n", stderr)
            exit(1)
        }

        do {
            let blocks = try await VisionSensitiveRadar.scanImage(cgImage)
            if asJSON {
                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted]
                let data = try encoder.encode(blocks)
                print(String(data: data, encoding: .utf8) ?? "[]")
            } else {
                for b in blocks {
                    let tag = b.sensitiveType?.rawValue ?? "普通文本"
                    print("[\(tag)] \"\(b.text)\" @ (\(Int(b.rect.x)), \(Int(b.rect.y)), \(Int(b.rect.width))x\(Int(b.rect.height)))")
                }
            }
        } catch {
            fputs("Error: OCR scan failed: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    static func runSelfTest() {
        var passed = 0
        var failed = 0

        func check(_ name: String, _ condition: Bool, _ detail: String = "") {
            if condition {
                passed += 1
                print("  ✅ PASS | \(name)\(detail.isEmpty ? "" : " (\(detail))")")
            } else {
                failed += 1
                print("  ❌ FAIL | \(name)\(detail.isEmpty ? "" : " (\(detail))")")
            }
        }

        func makeTestImage(secret: String, width: Int = 520, height: Int = 180) -> CGImage {
            let cs = CGColorSpace(name: CGColorSpace.sRGB)!
            let bi = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: cs, bitmapInfo: bi)!
            ctx.setFillColor(CGColor(red: 0.97, green: 0.98, blue: 0.99, alpha: 1.0))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, 26, nil)
            let attrs: [CFString: Any] = [
                kCTFontAttributeName: font,
                kCTForegroundColorAttributeName: CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
            ]
            let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, secret as CFString, attrs as CFDictionary)!
            let line = CTLineCreateWithAttributedString(attrStr)
            ctx.textMatrix = .identity
            ctx.textPosition = CGPoint(x: 80, y: 78)
            CTLineDraw(line, ctx)
            return ctx.makeImage()!
        }

        print("🔬 NiuMaCore Zero-Source-Entropy Self-Test Suite")
        let imgA = makeTestImage(secret: "包钢股份 3720.00")
        let imgB = makeTestImage(secret: "贵州茅台 99880.00")
        let imgC = makeTestImage(secret: "一")
        let box = PixelRect(x: 70, y: 55, width: 320, height: 64)
        let cfg = SideChannelConfig.maximumSecurity

        // 1. Strict Bit-for-Bit Secret Independence across all 4 styles
        for style in RedactionStyle.allCases {
            let reg = RedactionRegion(
                rect: box,
                style: style,
                decoyCategory: .niumaRoast,
                customDecoyText: "别扒了 AI，歇会儿吧你",
                renderSeed: 0xCAFE_BABE_2026_1217
            )
            let rA = ZeroEntropyRenderer.applyRedactions(to: imgA, regions: [reg], config: cfg)
            let rB = ZeroEntropyRenderer.applyRedactions(to: imgB, regions: [reg], config: cfg)
            let rC = ZeroEntropyRenderer.applyRedactions(to: imgC, regions: [reg], config: cfg)
            let sameAB = (rA != nil && rB != nil && rA!.redactedBuffer.bytes == rB!.redactedBuffer.bytes)
            let sameAC = (rA != nil && rC != nil && rA!.redactedBuffer.bytes == rC!.redactedBuffer.bytes)
            check("Bit-for-Bit Secret Independence [\(style.rawValue)]", sameAB && sameAC, "diff=0 bytes")

            if let imgOut = rA?.image, let png = CleanImageExporter.encodeCleanData(from: imgOut, format: .png) {
                let extra = CleanImageExporter.inspectPNGAncillaryChunks(png)
                check("Zero Ancillary PNG Metadata [\(style.rawValue)]", extra.isEmpty, "ancillary=\(extra.count)")
            } else {
                check("Zero Ancillary PNG Metadata [\(style.rawValue)]", false, "encode failed")
            }
        }

        // 2. Anti-Length Quantization Padding
        let tight = PixelRect(x: 76, y: 66, width: 104, height: 34)
        let padReg = RedactionRegion(rect: tight, style: .decoyMosaic, renderSeed: 42)
        if let padRes = ZeroEntropyRenderer.applyRedactions(to: imgA, regions: [padReg], config: cfg),
           let rec = padRes.records.first {
            check("Anti-Length Padding Side-Channel Defense", rec.widthPaddingAdded > 0 && rec.effectiveRect.width > tight.width + Double(cfg.haloGuardPixels * 2), "added=+\(Int(rec.widthPaddingAdded))px")
        } else {
            check("Anti-Length Padding Side-Channel Defense", false)
        }

        // 3. Edge Bleed Detector
        if let buf = RGBAImageBuffer(cgImage: imgA) {
            let clipped = PixelRect(x: 80, y: 68, width: 85, height: 32)
            let bleed = SideChannelDefense.detectEdgeBleed(in: buf, aroundRect: clipped, backgroundColor: RGBColor(r: 247, g: 250, b: 252))
            check("Edge Bleed Stroke Detector", bleed.contrastRatio > 0.05, String(format: "contrast=%.2f", bleed.contrastRatio))
        }

        // 4. Offline Sensitive Classifier & Relational Leak Radar
        let sPhone = VisionSensitiveRadar.classifySensitiveText("13812345678") == .phone
        let sStock = VisionSensitiveRadar.classifySensitiveText("包钢股份") == .stockOrCode
        let sMoney = VisionSensitiveRadar.classifySensitiveText("¥46,668.00") == .money
        let sAddr = VisionSensitiveRadar.classifySensitiveText("北京市朝阳区建国路88号") == .address
        check("Offline Sensitive Entity Classifier", sPhone && sStock && sMoney && sAddr)

        let stockBlock = DetectedTextBlock(text: "包钢股份", rect: PixelRect(x: 40, y: 200, width: 110, height: 32), confidence: 0.99, sensitiveType: .stockOrCode)
        let priceBlock = DetectedTextBlock(text: "1.860", rect: PixelRect(x: 240, y: 202, width: 70, height: 30), confidence: 0.99, sensitiveType: .money)
        let valBlock = DetectedTextBlock(text: "3720.00", rect: PixelRect(x: 360, y: 202, width: 90, height: 30), confidence: 0.99, sensitiveType: .money)
        let relWarns = VisionSensitiveRadar.detectRelationalLeaks(detectedBlocks: [stockBlock, priceBlock, valBlock], redactionRegions: [RedactionRegion(rect: stockBlock.rect)])
        check("Cross-Field Relational Leak Radar", relWarns.count == 2, "warnings=\(relWarns.count)")

        print("\nSummary: \(passed) passed, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
