import Foundation
import CoreGraphics
import Vision

/// 100% On-Device Offline Sensitive Info & Relational Side-Channel Radar powered by Apple Vision.
/// ZERO network access. All OCR and entity analysis run locally on Apple Silicon Neural Engine / CPU.
public enum VisionSensitiveRadar {

    /// Recognizes all text blocks in `image` offline and classifies potentially sensitive entities.
    public static func scanImage(_ image: CGImage) async throws -> [DetectedTextBlock] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: image, options: [:])
                do {
                    try handler.perform([request])
                    let observations = request.results ?? []
                    let imgW = Double(image.width)
                    let imgH = Double(image.height)

                    var blocks: [DetectedTextBlock] = []
                    blocks.reserveCapacity(observations.count)

                    for obs in observations {
                        guard let candidate = obs.topCandidates(1).first else { continue }
                        let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { continue }

                        // Vision boundingBox uses normalized bottom-left origin -> convert to top-left pixel coords
                        let bb = obs.boundingBox
                        let px = Double(bb.origin.x) * imgW
                        let py = (1.0 - Double(bb.origin.y + bb.size.height)) * imgH
                        let pw = Double(bb.size.width) * imgW
                        let ph = Double(bb.size.height) * imgH

                        let rect = PixelRect(x: px, y: py, width: pw, height: ph)
                        let sensitive = classifySensitiveText(text)
                        blocks.append(
                            DetectedTextBlock(
                                text: text,
                                rect: rect,
                                confidence: candidate.confidence,
                                sensitiveType: sensitive
                            )
                        )
                    }
                    continuation.resume(returning: blocks)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    /// Classifies common Chinese & international privacy-sensitive strings using fast offline heuristics.
    public static func classifySensitiveText(_ text: String) -> SensitiveEntityType? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }

        // 1. Chinese Mainland mobile phone (11 digits starting with 1[3-9])
        if matches(trimmed, pattern: #"(?<!\d)1[3-9]\d[\s-]?\d{4}[\s-]?\d{4}(?!\d)"#) {
            return .phone
        }
        // 2. Chinese ID Card (18 digits / trailing X)
        if matches(trimmed, pattern: #"(?<!\d)\d{6}(19|20)\d{2}(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])\d{3}[\dXx](?!\d)"#) {
            return .idCard
        }
        // 3. Bank card / long account number (12-19 digits, or tail digits with keyword)
        if matches(trimmed, pattern: #"(?<!\d)\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{3,7}(?!\d)"#)
            || matches(trimmed, pattern: #"(账号|尾号|卡号|账户)[\s:：*]*\d{4,}"#) {
            return .bankCard
        }
        // 4. Email
        if matches(trimmed, pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#) {
            return .email
        }
        // 5. Stock code / A-share name keywords
        if matches(trimmed, pattern: #"(?<!\d)(60[0135]\d{3}|00[0123]\d{3}|30[01]\d{3}|688\d{3})(?!\d)"#)
            || matches(trimmed, pattern: #"(股份|智控|科技|控股|集团|银行|证券|重工|药业|能源|ETF)$"#) {
            return .stockOrCode
        }
        // 6. Financial / monetary figures (MUST contain at least one digit — avoids flagging headers like "市值(元)")
        if matches(trimmed, pattern: #"[¥￥$]\s*[\d,]+(\.\d+)?"#)
            || matches(trimmed, pattern: #"^[+\-]?\d{1,3}(,\d{3})+(\.\d{1,4})?(元|万|亿|股|%)?$"#)
            || matches(trimmed, pattern: #"^[+\-]?\d{3,}(\.\d{1,4})?(元|万|亿|股|%)?$"#)
            || matches(trimmed, pattern: #"^[+\-]?\d+\.\d{1,4}(元|万|亿|股|%)?$"#)
            || matches(trimmed, pattern: #"^[+\-]\d+(\.\d+)?%?$"#) {
            return .money
        }
        // 7. Chinese street / delivery address markers (avoid false positives on financial terms like "市值/上市/市场")
        if trimmed.count >= 6 && (
            matches(trimmed, pattern: #"(省|市|区|县).{1,12}(路|街|巷|号|栋|幢|单元|室|大厦|广场|小区|花园|科技园|园区)"#)
            || matches(trimmed, pattern: #"(收货地址|地址|寄件地址|送达)[:：\s]"#)
            || matches(trimmed, pattern: #"(路|街|巷)\d+号"#)
            || matches(trimmed, pattern: #"(大厦|小区|花园|科技园).{0,6}(\d+|室|座|栋|幢)"#)
        ) {
            return .address
        }
        // 8. WeChat / handle cues
        if matches(trimmed, pattern: #"(微信号|wxid_|WeChat|QQ号)[:：\s]*[A-Za-z0-9_\-]{4,}"#) {
            return .wechatOrHandle
        }

        return nil
    }

    /// Detects Cross-Field Relational Side-Channel Leaks!
    /// Example (from the GPT-6.3 Astra article):
    /// User redacts a stock name ("包钢股份"), but leaves the same row's unit price ("1.860") or market value ("3720")
    /// unredacted — enabling AI to reverse-lookup the exact stock via external market prices!
    public static func detectRelationalLeaks(
        detectedBlocks: [DetectedTextBlock],
        redactionRegions: [RedactionRegion]
    ) -> [RelationalLeakWarning] {
        guard !detectedBlocks.isEmpty, !redactionRegions.isEmpty else { return [] }

        var warnings: [RelationalLeakWarning] = []
        var warnedBlockIDs = Set<UUID>()

        for block in detectedBlocks {
            // Skip blocks that are already covered by any redaction region
            let alreadyCovered = redactionRegions.contains { overlapRatio(block.rect, $0.rect) > 0.35 }
            if alreadyCovered { continue }

            // Check if this unredacted block contains numeric/financial/code data that can serve as a relational anchor
            let isRelationalAnchor = (block.sensitiveType == .money || block.sensitiveType == .stockOrCode || block.sensitiveType == .bankCard)
                || matches(block.text, pattern: #"[+\-]?\d+(\.\d+)?%?"#)
            guard isRelationalAnchor else { continue }
            guard !warnedBlockIDs.contains(block.id) else { continue }

            // Check if any redacted region sits on roughly the same horizontal row (table/list row alignment)
            for region in redactionRegions {
                let verticalDistance = abs(block.rect.midY - region.rect.midY)
                let rowTolerance = max(block.rect.height, region.rect.height) * 1.15
                let horizontalGap = max(0, max(block.rect.x - region.rect.maxX, region.rect.x - block.rect.maxX))

                if verticalDistance <= rowTolerance && horizontalGap > 2 {
                    warnedBlockIDs.insert(block.id)
                    warnings.append(
                        RelationalLeakWarning(
                            block: block,
                            relatedRegionID: region.id,
                            reason: "同行关联数值「\(block.text)」未打码，AI 可能通过收盘价/算术关系交叉反推已隐藏项"
                        )
                    )
                    break
                }
            }
        }

        return warnings
    }

    private static func overlapRatio(_ a: PixelRect, _ b: PixelRect) -> Double {
        let inter = a.cgRect.intersection(b.cgRect)
        guard !inter.isNull, a.area > 0 else { return 0 }
        return Double(inter.width * inter.height) / a.area
    }

    private static func matches(_ text: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}
