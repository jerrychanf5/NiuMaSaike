import Foundation
import CoreGraphics
import Vision
import ImageIO

/// 100% On-Device Offline Sensitive Info & Relational Side-Channel Radar powered by Apple Vision.
/// ZERO network access. All OCR and entity analysis run locally on Apple Silicon Neural Engine / CPU.
public enum VisionSensitiveRadar {

    /// Recognizes all text blocks in `image` offline and classifies potentially sensitive entities.
    public static func scanImage(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) async throws -> [DetectedTextBlock] {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
                request.usesLanguageCorrection = true

                let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
                do {
                    try handler.perform([request])
                    let observations = request.results ?? []
                    let imgW = Double(image.width)
                    let imgH = Double(image.height)

                    var blocks: [DetectedTextBlock] = []
                    blocks.reserveCapacity(observations.count)

                    for obs in observations {
                        let candidates = obs.topCandidates(3)
                        guard let primary = candidates.first else { continue }
                        let text = primary.string.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !text.isEmpty else { continue }

                        // Vision boundingBox uses normalized bottom-left origin -> convert to top-left pixel coords
                        let bb = obs.boundingBox
                        let px = Double(bb.origin.x) * imgW
                        let py = (1.0 - Double(bb.origin.y + bb.size.height)) * imgH
                        let pw = Double(bb.size.width) * imgW
                        let ph = Double(bb.size.height) * imgH

                        let rect = PixelRect(x: px, y: py, width: pw, height: ph).clamped(toWidth: image.width, height: image.height)
                        var sensitive = classifySensitiveText(text)
                        if sensitive == nil {
                            for alt in candidates.dropFirst() {
                                if let candidateType = classifySensitiveText(alt.string),
                                   [.phone, .idCard, .bankCard, .email, .stockOrCode, .money].contains(candidateType) {
                                    sensitive = candidateType
                                    break
                                }
                            }
                        }
                        blocks.append(
                            DetectedTextBlock(
                                text: text,
                                rect: rect,
                                confidence: primary.confidence,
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
        let trimmed = text.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return nil }

        // 1. Chinese Mainland mobile phone (11 digits starting with 1[3-9]) or labeled synthetic demo placeholder (000-0000-xxxx)
        if matches(trimmed, pattern: #"(?i)(?<!\d)(?:(?:\+?86[\s\-]?)|(?:\(86\)[\s\-]?))?1[3-9]\d[\s\-\.]?\d{4}[\s\-\.]?\d{4}(?!\d)"#)
            || matches(trimmed, pattern: #"(?:手机|联系电话|电话)[\s:：]+000[\s\-]0000[\s\-]\d{4}(?!\d)"#) {
            return .phone
        }
        // 2. Chinese ID Card (18 digits / trailing X)
        if let id = firstMatch(trimmed, pattern: #"(?i)(?<!\d)\d{6}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dX](?!\d)"#), isValidChineseID(id) {
            return .idCard
        }
        // 3. Bank card / long account number (12-19 digits, or tail digits with keyword)
        if matches(trimmed, pattern: #"(?<!\d)\d{4}[\s\-]?\d{4}[\s\-]?\d{4}[\s\-]?\d{3,7}(?!\d)"#)
            || matches(trimmed, pattern: #"(账号|尾号|卡号|账户)[\s:：*]*\d{4,}"#) {
            return .bankCard
        }
        if let naked = firstMatch(trimmed, pattern: #"(?<!\d)\d{13,19}(?!\d)"#), Set(naked).count > 1, luhn(naked) { return .bankCard }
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
        if matches(trimmed, pattern: #"(?i)(微信号|wxid_|wechat|QQ号)[:：\s]*[A-Za-z0-9_\-]{4,}"#) {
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

        let blocksSlice = detectedBlocks.prefix(400)
        let regionsSlice = redactionRegions.prefix(200)
        for block in blocksSlice {
            // Skip blocks that are already covered by any redaction region
            let blockCenter = CGPoint(x: block.rect.cgRect.midX, y: block.rect.cgRect.midY)
            let alreadyCovered = regionsSlice.contains { overlapRatio(block.rect, $0.rect) > 0.35 || $0.rect.cgRect.contains(blockCenter) }
            if alreadyCovered { continue }

            // Check if this unredacted block contains numeric/financial/code data that can serve as a relational anchor
            let isRelationalAnchor = (block.sensitiveType == .money || block.sensitiveType == .stockOrCode || block.sensitiveType == .bankCard)
                || matches(block.text, pattern: #"[+\-]?\d+(\.\d+)?%?"#)
                || matches(block.text, pattern: #"\d{4}[-/年]\d{1,2}"#)
                || matches(block.text, pattern: #"\d+(\.\d+)?\s*(元|万|亿|股|%|平方米|㎡|人|套|户)"#)
            guard isRelationalAnchor else { continue }
            guard !warnedBlockIDs.contains(block.id) else { continue }

            // Check if any redacted region sits on roughly the same horizontal row (table/list row alignment)
            for region in regionsSlice {
                let verticalDistance = abs(block.rect.midY - region.rect.midY)
                let rowTolerance = max(block.rect.height, region.rect.height) * 1.15
                let horizontalGap = max(block.rect.x - region.rect.maxX, region.rect.x - block.rect.maxX)
                let sameRow = verticalDistance <= rowTolerance && horizontalGap >= -4
                let verticalGap = max(block.rect.y - region.rect.maxY, region.rect.y - block.rect.maxY)
                let horizontalAligned = abs(block.rect.midX - region.rect.midX) <= max(block.rect.width, region.rect.width) * 0.65 || abs(block.rect.x - region.rect.x) <= 18
                let sameColumn = horizontalAligned && verticalGap >= -4 && verticalGap <= max(block.rect.height, region.rect.height) * 5.0

                if sameRow || sameColumn {
                    warnedBlockIDs.insert(block.id)
                    warnings.append(
                        RelationalLeakWarning(
                            block: block,
                            relatedRegionID: region.id,
                            reason: sameRow ? "同行关联数值「\(block.text)」未打码，AI 可能通过收盘价/算术关系交叉反推已隐藏项" : "同列关联数值「\(block.text)」未打码，AI 可能通过上下相邻行关系反推已隐藏项"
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

    private static func firstMatch(_ text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = regex.firstMatch(in: text, options: [], range: range), let r = Range(m.range, in: text) else { return nil }
        return String(text[r])
    }
    private static func isValidChineseID(_ id: String) -> Bool {
        let chars = Array(id.uppercased()); guard chars.count == 18 else { return false }
        let year = Int(String(chars[6...9]))!, month = Int(String(chars[10...11]))!, day = Int(String(chars[12...13]))!
        guard (1900...2099).contains(year), let date = Calendar(identifier: .gregorian).date(from: DateComponents(calendar: Calendar(identifier: .gregorian), year: year, month: month, day: day)), Calendar(identifier: .gregorian).component(.year, from: date) == year, Calendar(identifier: .gregorian).component(.month, from: date) == month, Calendar(identifier: .gregorian).component(.day, from: date) == day else { return false }
        let weights = [7,9,10,5,8,4,2,1,6,3,7,9,10,5,8,4,2], map = ["1","0","X","9","8","7","6","5","4","3","2"]
        let sum = zip(chars.prefix(17), weights).reduce(0) { $0 + (Int(String($1.0)) ?? 0) * $1.1 }
        return map[sum % 11] == String(chars[17])
    }
    private static func luhn(_ value: String) -> Bool {
        var sum = 0, parity = value.count % 2
        for (i, c) in value.enumerated() { guard let n = Int(String(c)) else { return false }; var v = n; if i % 2 == parity { v *= 2; if v > 9 { v -= 9 } }; sum += v }
        return sum % 10 == 0
    }
}
