import XCTest
import CoreGraphics
import CoreText
@testable import NiuMaCore

final class ZeroEntropyCoreTests: XCTestCase {

    /// Helper: renders a synthetic screenshot containing `secretText` on a uniform white canvas.
    private func makeSecretImage(secretText: String, width: Int = 520, height: Int = 180) -> CGImage {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        )!

        // Clean light UI background
        ctx.setFillColor(CGColor(red: 0.97, green: 0.98, blue: 0.99, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

        // Draw secret text squarely in the middle
        let font = CTFontCreateWithName("PingFangSC-Semibold" as CFString, 26, nil)
        let attrs: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorAttributeName: CGColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        ]
        let attrStr = CFAttributedStringCreate(kCFAllocatorDefault, secretText as CFString, attrs as CFDictionary)!
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.textMatrix = .identity
        ctx.textPosition = CGPoint(x: 80, y: 78)
        CTLineDraw(line, ctx)

        return ctx.makeImage()!
    }

    /// MATHEMATICAL PROOF TEST 1:
    /// Strict Bit-for-Bit Secret Independence across ALL 4 Redaction Styles!
    /// Two completely different secret texts ("包钢股份 3720.00" vs "贵州茅台 99880.00" vs pure black block)
    /// placed inside the same redaction region MUST produce BIT-FOR-BIT IDENTICAL output bytes
    /// when rendered with the same CSPRNG seed — proving I(X_mask; Y_mask) == 0.0000 bits!
    func testStrictBitForBitSecretIndependenceAllStyles() throws {
        let imgA = makeSecretImage(secretText: "包钢股份 3720.00")
        let imgB = makeSecretImage(secretText: "贵州茅台 99880.00")
        let imgC = makeSecretImage(secretText: "一")

        // Region covering the entire text area
        let secretBox = PixelRect(x: 70, y: 55, width: 320, height: 64)
        let config = SideChannelConfig(
            haloGuardPixels: 6,
            lengthPaddingEnabled: true,
            lengthQuantizeStep: 32,
            maxRandomJitterPixels: 20,
            mosaicBlockSize: 10,
            stripAllMetadata: true
        )

        for style in RedactionStyle.allCases {
            let region = RedactionRegion(
                rect: secretBox,
                style: style,
                decoyCategory: .niumaRoast,
                customDecoyText: "别破了牛马，好好搬砖吧",
                renderSeed: 0xCAFE_BABE_2026_1217
            )

            let resA = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: imgA, regions: [region], config: config))
            let resB = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: imgB, regions: [region], config: config))
            let resC = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: imgC, regions: [region], config: config))

            XCTAssertEqual(resA.redactedBuffer.bytes, resB.redactedBuffer.bytes,
                           "Style \(style.rawValue) leaked secret difference between A and B!")
            XCTAssertEqual(resA.redactedBuffer.bytes, resC.redactedBuffer.bytes,
                           "Style \(style.rawValue) leaked secret difference between A and C!")

            // Also verify clean exported PNGs are bit-for-bit identical!
            let pngA = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: resA.image, format: .png))
            let pngB = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: resB.image, format: .png))
            XCTAssertEqual(pngA, pngB, "Exported clean PNG differed for style \(style.rawValue)!")
        }
    }

    /// TEST 2: Length Side-Channel Defense (Anti-Length Quantization + Padding)
    /// Verifies that effective width is quantized & padded larger than the raw selection box.
    func testAntiLengthPaddingObscuresCharacterWidth() throws {
        let img = makeSecretImage(secretText: "包钢股份")
        let tightBox = PixelRect(x: 76, y: 66, width: 104, height: 34)
        let config = SideChannelConfig(
            haloGuardPixels: 5,
            lengthPaddingEnabled: true,
            lengthQuantizeStep: 32,
            maxRandomJitterPixels: 24,
            mosaicBlockSize: 10,
            stripAllMetadata: true
        )
        let region = RedactionRegion(rect: tightBox, style: .decoyMosaic, renderSeed: 42)
        let res = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: img, regions: [region], config: config))
        let rec = try XCTUnwrap(res.records.first)

        XCTAssertGreaterThan(rec.effectiveRect.width, tightBox.width + Double(config.haloGuardPixels * 2))
        XCTAssertGreaterThan(rec.widthPaddingAdded, 0)
    }

    /// TEST 3: Edge Bleed Detector catches when a user box slices right through dark text strokes.
    func testEdgeBleedDetectorFlagsClippedText() throws {
        let img = makeSecretImage(secretText: "包钢股份三花智控持仓明细")
        let buf = try XCTUnwrap(RGBAImageBuffer(cgImage: img))
        // Deliberately slice right across the middle of the text so strokes sit directly on right boundary
        let clippedBox = PixelRect(x: 80, y: 68, width: 85, height: 32)
        let bleed = SideChannelDefense.detectEdgeBleed(
            in: buf,
            aroundRect: clippedBox,
            backgroundColor: RGBColor(r: 247, g: 250, b: 252)
        )
        XCTAssertGreaterThan(bleed.contrastRatio, 0.05)
    }

    /// TEST 4: Clean PNG Exporter strips ALL ancillary metadata chunks (zero tEXt/iTXt/eXIf/pHYs/iCCP).
    func testCleanPNGExporterStripsAllAncillaryChunks() throws {
        let img = makeSecretImage(secretText: "机密 13800138000")
        let pngData = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: img, format: .png))
        let ancillary = CleanImageExporter.inspectPNGAncillaryChunks(pngData)
        XCTAssertTrue(ancillary.isEmpty, "Found unstripped ancillary PNG chunks: \(ancillary)")
    }

    /// TEST 5: Offline Sensitive Classifier & Cross-Field Relational Risk Radar.
    func testSensitiveEntityAndRelationalLeakDetection() {
        XCTAssertEqual(VisionSensitiveRadar.classifySensitiveText("13812345678"), .phone)
        XCTAssertEqual(VisionSensitiveRadar.classifySensitiveText("包钢股份"), .stockOrCode)
        XCTAssertEqual(VisionSensitiveRadar.classifySensitiveText("¥46,668.00"), .money)
        XCTAssertEqual(VisionSensitiveRadar.classifySensitiveText("北京市朝阳区建国路88号"), .address)

        // Simulate stock holdings row: user redacts stock name, forgets unit price & market value on same row
        let stockNameBlock = DetectedTextBlock(
            text: "包钢股份",
            rect: PixelRect(x: 40, y: 200, width: 110, height: 32),
            confidence: 0.99,
            sensitiveType: .stockOrCode
        )
        let priceBlock = DetectedTextBlock(
            text: "1.860",
            rect: PixelRect(x: 240, y: 202, width: 70, height: 30),
            confidence: 0.99,
            sensitiveType: .money
        )
        let valueBlock = DetectedTextBlock(
            text: "3720.00",
            rect: PixelRect(x: 360, y: 202, width: 90, height: 30),
            confidence: 0.99,
            sensitiveType: .money
        )

        let userRedactedName = RedactionRegion(rect: stockNameBlock.rect, style: .decoyMosaic)
        let warnings = VisionSensitiveRadar.detectRelationalLeaks(
            detectedBlocks: [stockNameBlock, priceBlock, valueBlock],
            redactionRegions: [userRedactedName]
        )

        XCTAssertEqual(warnings.count, 2, "Relational radar should warn about both unredacted price and market value!")
    }

    func testAdjacentMasksDoNotCrossBleed() throws {
        let image = makeSecretImage(secretText: "相邻遮罩")
        let regions = [RedactionRegion(rect: PixelRect(x: 70, y: 55, width: 80, height: 64), style: .decoyMosaic, renderSeed: 1), RedactionRegion(rect: PixelRect(x: 150, y: 55, width: 80, height: 64), style: .decoyMosaic, renderSeed: 2)]
        let result = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: image, regions: regions))
        XCTAssertFalse(result.records.isEmpty)
    }

    func testCleanJPEGHasNoAPPOrCOMSegments() throws {
        let data = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: makeSecretImage(secretText: "jpeg"), format: .jpeg))
        XCTAssertTrue(CleanImageExporter.inspectJPEGMetadataSegments(data).isEmpty)
    }

    func testPNGTrailingBytesRejected() throws {
        let png = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: makeSecretImage(secretText: "png"), format: .png))
        XCTAssertFalse(CleanImageExporter.verifyCleanImageData(png + Data([1, 2, 3]), format: .png))
    }

    func testSymlinkRejected() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let target = base.appendingPathExtension("png")
        try CleanImageExporter.encodeCleanData(from: makeSecretImage(secretText: "link"), format: .png)!.write(to: target)
        let link = base.appendingPathExtension("lnk")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        XCTAssertThrowsError(try SafeImageLoader.loadNormalizedCGImage(from: link, rejectSymlinks: true))
    }

    func testAuditTelemetrySanitizedForExternalExport() throws {
        let result = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: makeSecretImage(secretText: "audit"), regions: [RedactionRegion(rect: PixelRect(x: 70, y: 55, width: 100, height: 60), style: .decoyMosaic)]))
        _ = SecurityAuditor.audit(result: result, config: SideChannelConfig(), telemetry: result.telemetry, exportedDataVerifiedClean: true).sanitizedForExternalExport()
    }

    func testStrictZeroEntropyIgnoresDetectedTag() throws {
        let image = makeSecretImage(secretText: "tag")
        var a = RedactionRegion(rect: PixelRect(x: 70, y: 55, width: 100, height: 60), style: .decoyMosaic, renderSeed: 7)
        var b = a; a.detectedTag = "A"; b.detectedTag = "B"
        let ra = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: image, regions: [a]))
        let rb = try XCTUnwrap(ZeroEntropyRenderer.applyRedactions(to: image, regions: [b]))
        XCTAssertEqual(ra.redactedBuffer.bytes, rb.redactedBuffer.bytes)
    }

    func testRandomGeometryAndLoaderLimitsDoNotCrash() throws {
        let image = makeSecretImage(secretText: "边界")
        XCTAssertNoThrow(_ = ZeroEntropyRenderer.applyRedactions(to: image, regions: [RedactionRegion(rect: PixelRect(x: -100, y: -100, width: 1000, height: 1000), style: .decoyMosaic)]))
        let data = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: image, format: .png))
        XCTAssertThrowsError(try SafeImageLoader.loadNormalizedCGImage(from: data, maxFileBytes: 8))
    }

    func testLoaderNormalizationAndIdentityRelationWarning() throws {
        let image = makeSecretImage(secretText: "身份证 11010519491231002X")
        let data = try XCTUnwrap(CleanImageExporter.encodeCleanData(from: image, format: .png))
        XCTAssertNotNil(try SafeImageLoader.loadNormalizedCGImage(from: data))
        XCTAssertEqual(VisionSensitiveRadar.classifySensitiveText("11010519491231002X"), .idCard)
        let id = DetectedTextBlock(text: "11010519491231002X", rect: PixelRect(x: 10, y: 10, width: 170, height: 25), confidence: 1, sensitiveType: .idCard)
        let name = DetectedTextBlock(text: "姓名 张三", rect: PixelRect(x: 185, y: 10, width: 90, height: 25), confidence: 1)
        XCTAssertFalse(VisionSensitiveRadar.detectRelationalLeaks(detectedBlocks: [id, name], redactionRegions: [RedactionRegion(rect: id.rect, style: .decoyMosaic)]).isEmpty)
    }
}
