import SwiftUI
import NiuMaCore

/// Serene Frosted Porcelain-Mist Inspector (`#F2F6F4`) for Celadon Studio & Persimmon Seal.
/// - Zero Tailwind rainbow soup: Anodized Pine-Obsidian OCR Radar CTA, Warm Amber-Brass relational glaze,
///   Mineral Celadon-Jade safety metrics & global `.tint`.
/// - Replaces clunky system-blue dropdowns with tactile porcelain decoy persona chips!
struct InspectorPanelView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                securityStatusSection
                sectionDivider
                offlineRadarSection
                if state.activeStyle == .decoyMosaic || state.selectedRegion?.style == .decoyMosaic || state.regions.contains(where: { $0.style == .decoyMosaic }) {
                    sectionDivider
                    decoyVoiceSection
                }
                sectionDivider
                sideChannelSection
            }
        }
        .frame(width: 298)
        .background(NiuMaTheme.inspectorSurface)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(NiuMaTheme.borderHairline)
                .frame(width: 0.75)
        }
    }

    private var sectionDivider: some View {
        Rectangle()
            .fill(NiuMaTheme.borderHairline.opacity(0.75))
            .frame(height: 0.75)
            .padding(.horizontal, 18)
    }

    // MARK: - 1. Security Status Strip

    private var securityStatusSection: some View {
        let report = state.auditReport
        let count = report?.totalRegions ?? 0
        let relCount = state.relationalWarnings.count
        let edgeCount = report?.edgeBleedWarningCount ?? 0

        let badgeText: String
        let badgeBg: Color
        let badgeFg: Color
        let badgeBorder: Color

        if count == 0 {
            badgeText = "👇 拖个框试试"
            badgeBg = NiuMaTheme.recessedSurface
            badgeFg = NiuMaTheme.inkSecondary
            badgeBorder = NiuMaTheme.borderHairline
        } else if let r = report, (!r.dataFlowIsolationVerified || r.originalPixelSurvivalPercent > 0) {
            badgeText = "❌ 校验异常"
            badgeBg = NiuMaTheme.alertWash
            badgeFg = NiuMaTheme.alertInk
            badgeBorder = NiuMaTheme.alertBorder
        } else if state.isRenderingRedaction && report == nil {
            badgeText = "⏳ 核算中"
            badgeBg = NiuMaTheme.recessedSurface
            badgeFg = NiuMaTheme.inkSecondary
            badgeBorder = NiuMaTheme.borderHairline
        } else if relCount > 0 {
            badgeText = "👀 旁边露馅咯"
            badgeBg = NiuMaTheme.alertWash
            badgeFg = NiuMaTheme.alertInk
            badgeBorder = NiuMaTheme.alertBorder
        } else if edgeCount > 0 {
            badgeText = "✂️ 压到笔画啦"
            badgeBg = NiuMaTheme.primaryAccentWash
            badgeFg = NiuMaTheme.primaryAccentDeep
            badgeBorder = NiuMaTheme.primaryAccent.opacity(0.35)
        } else {
            badgeText = "🛡️ 稳了 S+"
            badgeBg = NiuMaTheme.safeSemantic
            badgeFg = NiuMaTheme.elevatedSurface
            badgeBorder = NiuMaTheme.safeSemantic
        }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                HStack(spacing: 6) {
                    NiuMaIcon(kind: .shieldSPlus, size: 16, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.safeSemantic)
                    Text("防窥体检")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
                Spacer()
                Text(badgeText)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundColor(badgeFg)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(badgeBg)
                    .clipShape(Capsule())
                    .overlay(Capsule().strokeBorder(badgeBorder, lineWidth: 0.75))
            }

            // Soft celadon-jade glaze metrics strip
            HStack(spacing: 8) {
                compactPill(label: "残留", value: report == nil ? "--" : String(format: "%.2f%%", report!.originalPixelSurvivalPercent), tint: (report?.originalPixelSurvivalPercent ?? 0) > 0 ? NiuMaTheme.alertWash : NiuMaTheme.safeWash, fg: (report?.originalPixelSurvivalPercent ?? 0) > 0 ? NiuMaTheme.alertInk : NiuMaTheme.safeInk, border: (report?.originalPixelSurvivalPercent ?? 0) > 0 ? NiuMaTheme.alertBorder : NiuMaTheme.safeBorder)
                compactPill(label: "互信息", value: report == nil ? "--" : String(format: "%.2f bit", report!.mutualInformationBits), tint: (report?.mutualInformationBits ?? 0) > 0 ? NiuMaTheme.alertWash : NiuMaTheme.safeWash, fg: (report?.mutualInformationBits ?? 0) > 0 ? NiuMaTheme.alertInk : NiuMaTheme.safeInk, border: (report?.mutualInformationBits ?? 0) > 0 ? NiuMaTheme.alertBorder : NiuMaTheme.safeBorder)
                compactPill(
                    label: "EXIF",
                    value: state.sideChannelConfig.stripAllMetadata ? (report?.metadataStrippedVerified == true ? "已验0段" : "导出剥离") : "保留",
                    tint: state.sideChannelConfig.stripAllMetadata ? NiuMaTheme.safeWash : NiuMaTheme.alertWash,
                    fg: state.sideChannelConfig.stripAllMetadata ? NiuMaTheme.safeInk : NiuMaTheme.alertInk,
                    border: state.sideChannelConfig.stripAllMetadata ? NiuMaTheme.safeBorder : NiuMaTheme.alertBorder
                )
            }

            Text(report?.summary ?? "在画布上拖个框，或点下方雷达一键灭掉全部敏感词。")
                .font(.system(size: 12))
                .foregroundColor(NiuMaTheme.inkSecondary)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)

            // Warm Amber-Parchment Glaze Relational Alert + Satin Brass Keycap
            if relCount > 0 {
                VStack(alignment: .leading, spacing: 9) {
                    Text("同行还有 \(relCount) 个关联数值没遮！AI 查收盘价或算术关系就能反推。")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.alertInk)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Button {
                        state.redactAllRelationalWarnings()
                    } label: {
                        HStack(spacing: 6) {
                            NiuMaIcon(kind: .boltShield, size: 14, primary: NiuMaTheme.alertButtonInk, accent: NiuMaTheme.primaryAccent)
                            Text("一键堵上全部漏网数值")
                                .font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(
                        SculptedKeycapStyle(
                            variant: .brass,
                            cornerRadius: 9,
                            verticalPadding: 8,
                            horizontalPadding: 10
                        )
                    )
                }
                .padding(12)
                .background(NiuMaTheme.alertWash)
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(NiuMaTheme.alertBorder, lineWidth: 0.75)
                )
            }
        }
        .padding(18)
    }

    private func compactPill(label: String, value: String, tint: Color, fg: Color, border: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(NiuMaTheme.inkMuted)
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(fg)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(tint)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(border.opacity(0.75), lineWidth: 0.6)
        )
    }

    // MARK: - 2. Offline Apple Vision Sensitive Radar (Anodized Pine-Obsidian Keycap!)

    private var offlineRadarSection: some View {
        let pending = state.sensitiveUnredactedBlocks.count

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    NiuMaIcon(kind: .radarPulse, size: 16, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.radarOverlay)
                    Text("离线敏感雷达")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
                Spacer()
                if state.isScanningOCR {
                    ProgressView().scaleEffect(0.65)
                } else {
                    Toggle("画布标注", isOn: $state.showOCROverlays)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                }
            }

            if pending > 0 {
                Button {
                    state.redactAllSensitiveBlocks()
                } label: {
                    HStack(spacing: 6) {
                        NiuMaIcon(kind: .sparkDemo, size: 14, primary: NiuMaTheme.elevatedSurface, accent: NiuMaTheme.safeGlow)
                        Text("一键灭掉 \(pending) 处敏感词")
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(
                    SculptedKeycapStyle(
                        variant: .obsidian,
                        cornerRadius: 10,
                        verticalPadding: 9,
                        horizontalPadding: 12
                    )
                )
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(NiuMaTheme.safeSemantic)
                    Text(state.detectedBlocks.isEmpty ? "本地 Vision 待命（不联网）" : "已识别的敏感词全部盖严实了")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                }
                .padding(.vertical, 7)
                .padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NiuMaTheme.recessedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(18)
    }

    // MARK: - 3. Playful "牛马诱饵" Speech Bubble + Tactile Category Chips (No System Blue Dropdown!)

    private var decoyVoiceSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    NiuMaIcon(kind: .decoyMask, size: 17, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.primaryAccent)
                    Text("牛马诱饵话术")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
                Spacer()
                Button {
                    state.rerollSelectedDecoy()
                } label: {
                    HStack(spacing: 5) {
                        NiuMaIcon(kind: .diceReroll, size: 13.5, primary: NiuMaTheme.alertInk, accent: NiuMaTheme.primaryAccent)
                        Text("换句骚话")
                            .font(.system(size: 11.5, weight: .semibold))
                    }
                }
                .buttonStyle(
                    QuietCeladonButtonStyle(
                        isActive: true,
                        activeFill: NiuMaTheme.alertWash,
                        activeForeground: NiuMaTheme.alertInk,
                        verticalPadding: 5,
                        horizontalPadding: 9
                    )
                )
            }

            // Clean tactile persona chips (replaces ugly native macOS blue popup!)
            let chipColumns = [GridItem(.adaptive(minimum: 74), spacing: 6)]
            LazyVGrid(columns: chipColumns, alignment: .leading, spacing: 6) {
                ForEach(DecoyCategory.allCases) { cat in
                    let active = state.activeDecoyCategory == cat
                    Button {
                        state.selectDecoyCategory(cat)
                    } label: {
                        Text(shortCategoryTitle(cat))
                            .font(.system(size: 11, weight: active ? .bold : .medium, design: .rounded))
                            .foregroundColor(active ? NiuMaTheme.elevatedSurface : NiuMaTheme.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(active ? NiuMaTheme.hardwareDark : NiuMaTheme.recessedSurface)
                            )
                            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }

            if state.activeDecoyCategory == .custom {
                TextField("写一句让 AI 算出来的假话…", text: Binding(get: { state.customDecoyText }, set: { state.updateCustomDecoy($0) }))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundColor(NiuMaTheme.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(NiuMaTheme.elevatedSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(NiuMaTheme.borderHairline, lineWidth: 0.75)
                    )
                    .onSubmit { state.updateCustomDecoy(state.customDecoyText) }
            }

            // Warm Amber-Parchment Glaze Quote Preview
            if let planted = state.selectedRecord?.plantedDecoyText ?? state.lastRecords.first(where: { $0.plantedDecoyText != nil })?.plantedDecoyText {
                VStack(alignment: .leading, spacing: 4) {
                    Text("AI 暴力破译 20 分钟后会算出来：")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.alertInk.opacity(0.8))
                    Text("「\(planted)」")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(11)
                .background(NiuMaTheme.alertWash)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(NiuMaTheme.alertBorder, lineWidth: 0.75)
                )
            }
        }
        .padding(18)
    }

    private func shortCategoryTitle(_ cat: DecoyCategory) -> String {
        switch cat {
        case .auto: return "智能匹配"
        case .niumaRoast: return "牛马嘲讽"
        case .fakeStock: return "暴富持仓"
        case .fakeAddress: return "火星地址"
        case .custom: return "自定义词"
        }
    }

    // MARK: - 4. Precision Side-Channel Controls (Unified Mineral Celadon-Jade Tint)

    private var sideChannelSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("防偷窥微调")
                .font(.system(size: 13.5, weight: .bold, design: .rounded))
                .foregroundColor(NiuMaTheme.inkPrimary)

            Toggle(isOn: Binding(
                get: { state.sideChannelConfig.lengthPaddingEnabled },
                set: {
                    state.sideChannelConfig.lengthPaddingEnabled = $0
                    state.recomputeRedaction()
                }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("随机加宽防猜字数")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                    Text("打乱遮罩框宽度，废掉四字股票名猜测")
                        .font(.system(size: 11))
                        .foregroundColor(NiuMaTheme.inkMuted)
                }
            }
            .toggleStyle(.switch)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("边缘防漏吞噬")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                    Spacer()
                    Text("+\(state.sideChannelConfig.haloGuardPixels) px")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(NiuMaTheme.safeInk)
                }
                Slider(
                    value: Binding(
                        get: { Double(state.sideChannelConfig.haloGuardPixels) },
                        set: {
                            state.sideChannelConfig.haloGuardPixels = Int($0)
                            state.recomputeRedaction()
                        }
                    ),
                    in: 0...14,
                    step: 1
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("伪码颗粒大小")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                    Spacer()
                    Text("\(state.sideChannelConfig.mosaicBlockSize) px")
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                }
                Slider(
                    value: Binding(
                        get: { Double(state.sideChannelConfig.mosaicBlockSize) },
                        set: {
                            state.sideChannelConfig.mosaicBlockSize = Int($0)
                            state.recomputeRedaction()
                        }
                    ),
                    in: 6...22,
                    step: 2
                )
            }

            Toggle(isOn: Binding(
                get: { state.sideChannelConfig.stripAllMetadata },
                set: {
                    state.sideChannelConfig.stripAllMetadata = $0
                    state.recomputeRedaction()
                }
            )) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("导出扒光 EXIF / 元数据")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                    Text("重建扁平纯位图，清零 macOS 隐藏属性")
                        .font(.system(size: 11))
                        .foregroundColor(NiuMaTheme.inkMuted)
                }
            }
            .toggleStyle(.switch)
        }
        .padding(18)
    }
}
