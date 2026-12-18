import Foundation
import CoreGraphics

/// Computes live quantitative anti-AI-cracking audit reports for redacted images.
public enum SecurityAuditor {

    /// Generates a comprehensive SecurityAuditReport from a completed `RedactionResult`.
    public static func audit(
        result: RedactionResult,
        config: SideChannelConfig,
        relationalWarnings: [RelationalLeakWarning] = [],
        telemetry: RedactionVerificationTelemetry? = nil,
        exportedDataVerifiedClean: Bool? = nil
    ) -> SecurityAuditReport {
        let effectiveTelemetry = telemetry ?? result.telemetry
        let total = result.records.count
        let edgeBleedWarnings = result.records.filter { $0.edgeBleedDetected }.count
        let relCount = relationalWarnings.count

        // Because ZeroEntropyRenderer NEVER passes original interior pixels to synthesizePatch
        // and performs direct opaque overwrite (alpha = 255), mathematical survival & mutual information are strictly 0.
        let survivalPercent = (!effectiveTelemetry.buffersDimensionMatched || !effectiveTelemetry.allOpaqueAlphaVerified) ? 100.0 : effectiveTelemetry.measuredUnoverwrittenPercent
        let miBits = (effectiveTelemetry.dataFlowIsolationVerified && effectiveTelemetry.unoverwrittenPixelCount == 0) ? 0.0 : effectiveTelemetry.measuredDiscretizedMIBits

        let grade: String
        let summary: String

        if !effectiveTelemetry.buffersDimensionMatched || !effectiveTelemetry.allOpaqueAlphaVerified || effectiveTelemetry.unoverwrittenPixelCount > 0 {
            grade = "❌ 校验异常"
            summary = "缓冲区尺寸或不透明覆盖校验未通过。"
        } else if total == 0 {
            grade = "👇 拖个框试试"
            summary = "在画布上拖个框，或点下方雷达一键灭掉全部敏感词。"
        } else if config.lengthPaddingEnabled && config.haloGuardPixels >= 4 && config.stripAllMetadata && edgeBleedWarnings == 0 && relCount == 0 {
            grade = "🛡️ 稳了 S+"
            summary = "原始像素已原地超度（I = 0.0000 bit），防猜字数、防边缘漏字与 EXIF 剥离全部就位。"
        } else if relCount > 0 {
            grade = "👀 旁边露馅咯"
            summary = "已打码区 0 像素残留，但同行还有 \(relCount) 处关联数值未遮，AI 可能查收盘价交叉反推。"
        } else if edgeBleedWarnings > 0 {
            grade = "✂️ 压到笔画啦"
            summary = "已打码区 0 像素残留，但有 \(edgeBleedWarnings) 处边框疑似压到笔画边缘，建议微调框选或加宽吞噬。"
        } else {
            grade = "A 零源熵保护"
            summary = "已打码区 0 像素残留；建议同时开启「随机加宽」与「扒光 EXIF」封死全部侧信道。"
        }

        return SecurityAuditReport(
            totalRegions: total,
            originalPixelSurvivalPercent: survivalPercent,
            mutualInformationBits: miBits,
            lengthPaddingActive: config.lengthPaddingEnabled,
            haloGuardPixels: config.haloGuardPixels,
            edgeBleedWarningCount: edgeBleedWarnings,
            relationalWarningCount: relCount,
            metadataStripped: exportedDataVerifiedClean ?? config.stripAllMetadata,
            records: result.records,
            securityGrade: grade,
            summary: summary,
            measuredEmpiricalMIBits: effectiveTelemetry.measuredDiscretizedMIBits,
            measuredMaxCorrelation: effectiveTelemetry.maxEmpiricalLuminanceCorrelation,
            metadataStripRequested: config.stripAllMetadata,
            metadataStrippedVerified: exportedDataVerifiedClean ?? false,
            dataFlowIsolationVerified: effectiveTelemetry.dataFlowIsolationVerified
        )
    }

    /// Computes empirical Pearson correlation coefficient between original luminance and redacted luminance
    /// inside an effective rect (for unit tests & CLI telemetry verification).
    /// Note: Even with independent signals, finite-sample empirical correlation hovers near 0.0 (not exact 0 on tiny samples),
    /// whereas our bit-for-bit Secret-Independence Test proves mathematically exact 0.0000 bits!
    public static func empiricalLuminanceCorrelation(
        original: RGBAImageBuffer,
        redacted: RGBAImageBuffer,
        in rect: PixelRect
    ) -> Double {
        guard rect.x.isFinite, rect.y.isFinite, rect.width.isFinite, rect.height.isFinite,
              rect.width > 0, rect.height > 0,
              original.width == redacted.width, original.height == redacted.height,
              original.width > 0, original.height > 0 else { return 0 }
        let minX = max(0, Int(floor(rect.x)))
        let minY = max(0, Int(floor(rect.y)))
        let maxX = min(original.width, Int(ceil(rect.maxX)))
        let maxY = min(original.height, Int(ceil(rect.maxY)))
        guard minX < maxX, minY < maxY else { return 0 }

        var xs: [Double] = []
        var ys: [Double] = []
        for y in minY..<maxY {
            for x in minX..<maxX {
                xs.append(original.pixel(x: x, y: y).luminance)
                ys.append(redacted.pixel(x: x, y: y).luminance)
            }
        }
        let n = Double(xs.count)
        guard n > 1 else { return 0 }
        let meanX = xs.reduce(0, +) / n
        let meanY = ys.reduce(0, +) / n

        var num = 0.0
        var denX = 0.0
        var denY = 0.0
        for i in 0..<xs.count {
            let dx = xs[i] - meanX
            let dy = ys[i] - meanY
            num += dx * dy
            denX += dx * dx
            denY += dy * dy
        }
        let denom = sqrt(denX * denY)
        guard denom > 1e-12 else { return 0 }
        return num / denom
    }
}
