import Foundation
import CoreGraphics

/// Zero-source-entropy redaction visual modes.
/// Every mode guarantees I(X_mask; Y_mask) == 0 bits:
/// NO pixel inside the redaction region is ever read or sampled during synthesis.
public enum RedactionStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    /// Wipes original pixels completely, renders synthetic humorous decoy text matching the UI theme,
    /// then pixelates the FAKE text. Looks like classic mosaic, fools AI crackers into decoding jokes.
    case decoyMosaic = "decoy_mosaic"

    /// Synthesizes realistic mosaic tiles purely from outer-perimeter background palette + CSPRNG.
    case zeroEntropyMosaic = "zero_entropy_mosaic"

    /// Clean opaque matte pill/block tinted to harmonize with surrounding UI background.
    case cleanMatte = "clean_matte"

    /// Playful high-contrast "牛马机密 / 已物理销毁" opaque pixel seal stamp.
    case niumaStamp = "niuma_stamp"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .decoyMosaic: return "牛马诱饵码"
        case .zeroEntropyMosaic: return "零熵伪马赛克"
        case .cleanMatte: return "极简融肤色块"
        case .niumaStamp: return "牛马像素封条"
        }
    }

    public var subtitle: String {
        switch self {
        case .decoyMosaic: return "销毁原像素并植入假字伪码，反杀 AI 破解"
        case .zeroEntropyMosaic: return "外圈取色 + CSPRNG 伪造色块，0 信息泄露"
        case .cleanMatte: return "柔和纯色实心覆盖，干净利落无残留"
        case .niumaStamp: return "不透明像素防窥封条，硬核又有趣"
        }
    }

    public var iconName: String {
        switch self {
        case .decoyMosaic: return "theatermasks.fill"
        case .zeroEntropyMosaic: return "checkerboard.rectangle"
        case .cleanMatte: return "rectangle.fill"
        case .niumaStamp: return "seal.fill"
        }
    }
}

/// Decoy text theme category for Decoy Mosaic mode.
public enum DecoyCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto = "auto"
    case niumaRoast = "niuma_roast"
    case fakeStock = "fake_stock"
    case fakeAddress = "fake_address"
    case custom = "custom"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .auto: return "智能匹配诱饵"
        case .niumaRoast: return "牛马嘲讽语录"
        case .fakeStock: return "伪造暴富持仓"
        case .fakeAddress: return "火星虚假地址"
        case .custom: return "自定义诱饵词"
        }
    }
}

/// Side-channel protection settings applied to every redaction region.
public struct SideChannelConfig: Codable, Equatable, Sendable {
    /// Safety margin (in pixels) expanded around user's drawn box to swallow anti-aliasing halos and ascenders/descenders.
    public var haloGuardPixels: Int

    /// When enabled, pads & quantizes box width so AI cannot infer character count from redaction width.
    public var lengthPaddingEnabled: Bool

    /// Quantization bucket step in pixels for anti-length-leakage padding.
    public var lengthQuantizeStep: Int

    /// Maximum random extra horizontal padding (in pixels) added per side when lengthPaddingEnabled is true.
    public var maxRandomJitterPixels: Int

    /// Synthetic mosaic tile size in pixels (for decoyMosaic & zeroEntropyMosaic).
    public var mosaicBlockSize: Int

    /// Strip all EXIF, PNG text chunks, thumbnails, and extended attributes on export.
    public var stripAllMetadata: Bool
    public var strictZeroSemanticEntropy: Bool

    public init(
        haloGuardPixels: Int = 5,
        lengthPaddingEnabled: Bool = true,
        lengthQuantizeStep: Int = 32,
        maxRandomJitterPixels: Int = 24,
        mosaicBlockSize: Int = 10,
        stripAllMetadata: Bool = true,
        strictZeroSemanticEntropy: Bool = true
    ) {
        self.haloGuardPixels = max(0, min(haloGuardPixels, 24))
        self.lengthPaddingEnabled = lengthPaddingEnabled
        self.lengthQuantizeStep = max(8, min(lengthQuantizeStep, 128))
        self.maxRandomJitterPixels = max(0, min(maxRandomJitterPixels, 96))
        self.mosaicBlockSize = max(4, min(mosaicBlockSize, 32))
        self.stripAllMetadata = stripAllMetadata
        self.strictZeroSemanticEntropy = strictZeroSemanticEntropy
    }

    public static let maximumSecurity = SideChannelConfig(
        haloGuardPixels: 6,
        lengthPaddingEnabled: true,
        lengthQuantizeStep: 40,
        maxRandomJitterPixels: 28,
        mosaicBlockSize: 10,
        stripAllMetadata: true
    )
}

/// Normalized or pixel-space rectangle representing a user-selected redaction region.
/// Coordinates use standard image pixel coordinates (origin top-left: x right, y down).
public struct PixelRect: Codable, Equatable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x.isFinite ? x : 0
        self.y = y.isFinite ? y : 0
        self.width = width.isFinite ? max(0, width) : 0
        self.height = height.isFinite ? max(0, height) : 0
    }

    public init(_ cgRect: CGRect) {
        self.init(x: Double(cgRect.origin.x), y: Double(cgRect.origin.y), width: Double(cgRect.size.width), height: Double(cgRect.size.height))
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2.0 }
    public var midY: Double { y + height / 2.0 }
    public var area: Double { width * height }
    public var isValidFinitePositive: Bool { x.isFinite && y.isFinite && width.isFinite && height.isFinite && width > 0 && height > 0 }

    public func clamped(toWidth imageWidth: Int, height imageHeight: Int) -> PixelRect {
        guard imageWidth > 0, imageHeight > 0 else { return PixelRect(x: 0, y: 0, width: 0, height: 0) }
        let safeX = x.isFinite ? x : 0, safeY = y.isFinite ? y : 0
        let safeMaxX = (x + width).isFinite ? x + width : (x >= 0 ? Double(imageWidth) : 0)
        let safeMaxY = (y + height).isFinite ? y + height : (y >= 0 ? Double(imageHeight) : 0)
        let clampedX = max(0, min(Double(imageWidth), safeX))
        let clampedY = max(0, min(Double(imageHeight), safeY))
        let clampedMaxX = max(clampedX, min(Double(imageWidth), safeMaxX))
        let clampedMaxY = max(clampedY, min(Double(imageHeight), safeMaxY))
        return PixelRect(
            x: floor(clampedX),
            y: floor(clampedY),
            width: ceil(clampedMaxX) - floor(clampedX),
            height: ceil(clampedMaxY) - floor(clampedY)
        )
    }
}

/// A single redaction item placed by the user or auto-detected by Vision radar.
public struct RedactionRegion: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    /// Original user-drawn rectangle in top-left image pixel coordinates.
    public var rect: PixelRect
    /// Visual style used to synthesize the replacement pixels.
    public var style: RedactionStyle
    /// Decoy category for `.decoyMosaic`.
    public var decoyCategory: DecoyCategory
    /// Optional explicit decoy phrase (overrides bank when non-empty).
    public var customDecoyText: String?
    /// Optional stamp label for `.niumaStamp`.
    public var customStampLabel: String?
    /// Optional fixed seed per region so editing/preview stays visually stable while still CSPRNG-generated at creation time.
    public var renderSeed: UInt64
    /// Optional detected entity label (e.g. "手机号", "金额", "持仓名称").
    public var detectedTag: String?

    private enum CodingKeys: String, CodingKey { case id, rect, style, decoyCategory, customDecoyText, customStampLabel, detectedTag }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id); try c.encode(rect, forKey: .rect); try c.encode(style, forKey: .style)
        try c.encode(decoyCategory, forKey: .decoyCategory); try c.encode(customDecoyText, forKey: .customDecoyText)
        try c.encode(customStampLabel, forKey: .customStampLabel); try c.encode(detectedTag, forKey: .detectedTag)
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decode(UUID.self, forKey: .id); self.rect = try c.decode(PixelRect.self, forKey: .rect)
        self.style = try c.decode(RedactionStyle.self, forKey: .style); self.decoyCategory = try c.decode(DecoyCategory.self, forKey: .decoyCategory)
        self.customDecoyText = try c.decodeIfPresent(String.self, forKey: .customDecoyText); self.customStampLabel = try c.decodeIfPresent(String.self, forKey: .customStampLabel)
        self.detectedTag = try c.decodeIfPresent(String.self, forKey: .detectedTag); self.renderSeed = CSPRNG.randomUInt64()
    }

    public init(
        id: UUID = UUID(),
        rect: PixelRect,
        style: RedactionStyle = .decoyMosaic,
        decoyCategory: DecoyCategory = .auto,
        customDecoyText: String? = nil,
        customStampLabel: String? = nil,
        renderSeed: UInt64 = CSPRNG.randomUInt64(),
        detectedTag: String? = nil
    ) {
        self.id = id
        self.rect = rect
        self.style = style
        self.decoyCategory = decoyCategory
        self.customDecoyText = customDecoyText
        self.customStampLabel = customStampLabel
        self.renderSeed = renderSeed
        self.detectedTag = detectedTag
    }
}

/// RGB color in 0...255 space.
public struct RGBColor: Codable, Equatable, Hashable, Sendable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    /// Relative luminance in 0.0...1.0
    public var luminance: Double {
        (0.2126 * Double(r) + 0.7152 * Double(g) + 0.0722 * Double(b)) / 255.0
    }

    public var isLight: Bool {
        luminance > 0.52
    }

    public var cgColor: CGColor {
        CGColor(
            colorSpace: CGColorSpaceCreateDeviceRGB(),
            components: [CGFloat(r) / 255.0, CGFloat(g) / 255.0, CGFloat(b) / 255.0, 1.0]
        )!
    }

    public func adjusted(delta: Int) -> RGBColor {
        func clamp(_ v: Int) -> UInt8 { UInt8(max(0, min(255, v))) }
        return RGBColor(
            r: clamp(Int(r) + delta),
            g: clamp(Int(g) + delta),
            b: clamp(Int(b) + delta)
        )
    }
}

/// Palette sampled EXCLUSIVELY from the safe outer perimeter outside the expanded mask.
/// Guaranteed to contain zero samples from inside the secret region.
public struct PerimeterPalette: Codable, Equatable, Sendable {
    /// Dominant background color of the surrounding UI (mode/median cluster).
    public var backgroundColor: RGBColor
    /// Harmonized foreground ink color derived PURELY from background luminance (never from secret text!).
    public var syntheticInkColor: RGBColor
    /// Subtle accent color derived purely from background for matte / mosaic harmony.
    public var accentColor: RGBColor

    public init(backgroundColor: RGBColor) {
        self.backgroundColor = backgroundColor
        if backgroundColor.isLight {
            self.syntheticInkColor = RGBColor(r: 28, g: 31, b: 36)
            self.accentColor = backgroundColor.adjusted(delta: -18)
        } else {
            self.syntheticInkColor = RGBColor(r: 232, g: 236, b: 242)
            self.accentColor = backgroundColor.adjusted(delta: 22)
        }
    }
}

/// Computed execution record for one redacted region after side-channel expansion.
public struct AppliedRedactionRecord: Codable, Equatable, Sendable {
    public var regionID: UUID
    public var originalRect: PixelRect
    public var effectiveRect: PixelRect
    public var style: RedactionStyle
    public var plantedDecoyText: String?
    public var edgeBleedDetected: Bool
    public var edgeBleedRatio: Double
    public var widthPaddingAdded: Double
    public var lengthProtectionComplete: Bool

    public init(
        regionID: UUID,
        originalRect: PixelRect,
        effectiveRect: PixelRect,
        style: RedactionStyle,
        plantedDecoyText: String?,
        edgeBleedDetected: Bool,
        edgeBleedRatio: Double,
        widthPaddingAdded: Double,
        lengthProtectionComplete: Bool = true
    ) {
        self.regionID = regionID
        self.originalRect = originalRect
        self.effectiveRect = effectiveRect
        self.style = style
        self.plantedDecoyText = plantedDecoyText
        self.edgeBleedDetected = edgeBleedDetected
        self.edgeBleedRatio = edgeBleedRatio
        self.widthPaddingAdded = widthPaddingAdded
        self.lengthProtectionComplete = lengthProtectionComplete
    }
}

public struct RedactionVerificationTelemetry: Codable, Equatable, Sendable {
    public var buffersDimensionMatched: Bool; public var allOpaqueAlphaVerified: Bool; public var totalMaskedPixels: Int
    public var unoverwrittenPixelCount: Int; public var measuredUnoverwrittenPercent: Double; public var maxEmpiricalLuminanceCorrelation: Double
    public var measuredDiscretizedMIBits: Double; public var dataFlowIsolationVerified: Bool
    public init(buffersDimensionMatched: Bool, allOpaqueAlphaVerified: Bool, totalMaskedPixels: Int, unoverwrittenPixelCount: Int, measuredUnoverwrittenPercent: Double, maxEmpiricalLuminanceCorrelation: Double, measuredDiscretizedMIBits: Double, dataFlowIsolationVerified: Bool) {
        self.buffersDimensionMatched = buffersDimensionMatched; self.allOpaqueAlphaVerified = allOpaqueAlphaVerified; self.totalMaskedPixels = totalMaskedPixels; self.unoverwrittenPixelCount = unoverwrittenPixelCount; self.measuredUnoverwrittenPercent = measuredUnoverwrittenPercent; self.maxEmpiricalLuminanceCorrelation = maxEmpiricalLuminanceCorrelation; self.measuredDiscretizedMIBits = measuredDiscretizedMIBits; self.dataFlowIsolationVerified = dataFlowIsolationVerified
    }
}

/// Sensitive entity detected by offline Apple Vision OCR.
public enum SensitiveEntityType: String, Codable, CaseIterable, Sendable {
    case phone = "手机号"
    case idCard = "身份证/证件"
    case bankCard = "银行卡/账号"
    case money = "金额/财务数值"
    case stockOrCode = "证券/代码"
    case email = "邮箱/账号"
    case address = "地址信息"
    case wechatOrHandle = "社交账号"
    case relationalNumeric = "关联数值"

    public var badgeColorHex: String {
        switch self {
        case .phone, .idCard, .bankCard: return "#EF4444"
        case .money, .stockOrCode: return "#F59E0B"
        case .address, .email, .wechatOrHandle: return "#8B5CF6"
        case .relationalNumeric: return "#F97316"
        }
    }
}

/// OCR detected text box (in top-left image pixel coordinates).
public struct DetectedTextBlock: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var text: String
    public var rect: PixelRect
    public var confidence: Float
    public var sensitiveType: SensitiveEntityType?

    public init(
        id: UUID = UUID(),
        text: String,
        rect: PixelRect,
        confidence: Float,
        sensitiveType: SensitiveEntityType? = nil
    ) {
        self.id = id
        self.text = text
        self.rect = rect
        self.confidence = confidence
        self.sensitiveType = sensitiveType
    }
}

/// Warning raised when an unredacted text/number sits in the same row/table as a redacted block.
public struct RelationalLeakWarning: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var block: DetectedTextBlock
    public var relatedRegionID: UUID
    public var reason: String

    public init(
        id: UUID = UUID(),
        block: DetectedTextBlock,
        relatedRegionID: UUID,
        reason: String
    ) {
        self.id = id
        self.block = block
        self.relatedRegionID = relatedRegionID
        self.reason = reason
    }
}

/// Quantitative security report shown live in the UI and emitted by CLI audit.
public struct SecurityAuditReport: Codable, Equatable, Sendable {
    public var totalRegions: Int
    public var originalPixelSurvivalPercent: Double
    public var mutualInformationBits: Double
    public var lengthPaddingActive: Bool
    public var haloGuardPixels: Int
    public var edgeBleedWarningCount: Int
    public var relationalWarningCount: Int
    public var metadataStripped: Bool
    public var records: [AppliedRedactionRecord]
    public var securityGrade: String
    public var summary: String
    public var measuredEmpiricalMIBits: Double
    public var measuredMaxCorrelation: Double
    public var metadataStripRequested: Bool
    public var metadataStrippedVerified: Bool
    public var dataFlowIsolationVerified: Bool

    public init(
        totalRegions: Int,
        originalPixelSurvivalPercent: Double,
        mutualInformationBits: Double,
        lengthPaddingActive: Bool,
        haloGuardPixels: Int,
        edgeBleedWarningCount: Int,
        relationalWarningCount: Int,
        metadataStripped: Bool,
        records: [AppliedRedactionRecord],
        securityGrade: String,
        summary: String,
        measuredEmpiricalMIBits: Double = 0,
        measuredMaxCorrelation: Double = 0,
        metadataStripRequested: Bool = true,
        metadataStrippedVerified: Bool = false,
        dataFlowIsolationVerified: Bool = true
    ) {
        self.totalRegions = totalRegions
        self.originalPixelSurvivalPercent = originalPixelSurvivalPercent
        self.mutualInformationBits = mutualInformationBits
        self.lengthPaddingActive = lengthPaddingActive
        self.haloGuardPixels = haloGuardPixels
        self.edgeBleedWarningCount = edgeBleedWarningCount
        self.relationalWarningCount = relationalWarningCount
        self.metadataStripped = metadataStripped
        self.records = records
        self.securityGrade = securityGrade
        self.summary = summary
        self.measuredEmpiricalMIBits = measuredEmpiricalMIBits; self.measuredMaxCorrelation = measuredMaxCorrelation; self.metadataStripRequested = metadataStripRequested; self.metadataStrippedVerified = metadataStrippedVerified; self.dataFlowIsolationVerified = dataFlowIsolationVerified
    }
    public func sanitizedForExternalExport() -> SecurityAuditReport {
        var copy = self
        copy.records = records.map { rec in var r = rec; r.originalRect = r.effectiveRect; r.widthPaddingAdded = 0; r.plantedDecoyText = nil; r.edgeBleedRatio = r.edgeBleedDetected ? 1.0 : 0.0; return r }
        return copy
    }
}
