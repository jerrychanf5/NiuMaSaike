import SwiftUI
import NiuMaCore

/// Main macOS Studio Window for 牛马赛克 (NiuMaSaike) — Celadon Studio & Persimmon Seal.
/// Applies global `.tint(NiuMaTheme.safeSemantic)` so every native macOS control harmonizes cleanly.
struct MainEditorView: View {
    @ObservedObject var state: AppState

    var body: some View {
        VStack(spacing: 0) {
            if state.sourceImage == nil {
                ZStack(alignment: .bottom) {
                    WelcomeDropView(state: state)
                    toastOverlay.padding(.bottom, 86)
                }
            } else {
                editorToolbar

                HStack(spacing: 0) {
                    ZStack(alignment: .bottom) {
                        InteractiveCanvasView(state: state)
                        VStack(spacing: 10) {
                            toastOverlay
                            floatingStyleDock
                        }
                        .padding(.bottom, 18)
                    }

                    if state.showInspector {
                        InspectorPanelView(state: state)
                    }
                }
            }
        }
        .background(NiuMaTheme.canvasStage)
        .tint(NiuMaTheme.safeSemantic)
        .preferredColorScheme(.light)
        .frame(minWidth: 980, minHeight: 670)
    }

    @ViewBuilder
    private var toastOverlay: some View {
        if let message = state.toastMessage {
            HStack(spacing: 8) {
                Image(systemName: state.toastIsError ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(state.toastIsError ? NiuMaTheme.alertButtonFill : NiuMaTheme.safeGlow)
                Text(message)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(NiuMaTheme.elevatedSurface)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(NiuMaTheme.hardwareDark)
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.75)
            )
            .shadow(color: NiuMaTheme.shadowTint.opacity(0.24), radius: 14, y: 6)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(message)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: - Frosted Porcelain-Mist Studio Toolbar

    private var editorToolbar: some View {
        HStack(spacing: 10) {
            Button {
                returnToWelcomePage()
            } label: {
                HStack(spacing: 7) {
                    if let icon = AssetLoader.loadNSImage(named: "AppIcon-1024") {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 24, height: 24)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                    Text("牛马赛克")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
            }
            .buttonStyle(.plain)
            .help("返回欢迎页")
            .padding(.leading, 72)

            Rectangle()
                .fill(NiuMaTheme.borderHairline)
                .frame(width: 0.75, height: 18)

            Button {
                state.captureFromScreen()
            } label: {
                HStack(spacing: 5) {
                    NiuMaIcon(kind: .captureCrop, size: 15, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.primaryAccent)
                    Text("截屏")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
            }
            .buttonStyle(QuietCeladonButtonStyle())

            Button {
                state.importFromClipboard()
            } label: {
                HStack(spacing: 5) {
                    NiuMaIcon(kind: .pasteBoard, size: 14.5, primary: NiuMaTheme.inkSecondary, accent: NiuMaTheme.primaryAccent)
                    Text("粘贴")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
            }
            .buttonStyle(QuietCeladonButtonStyle())

            Button {
                state.openImagePanel()
            } label: {
                HStack(spacing: 5) {
                    NiuMaIcon(kind: .folderImage, size: 14.5, primary: NiuMaTheme.inkSecondary, accent: NiuMaTheme.safeSemantic)
                    Text("换图")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                }
            }
            .buttonStyle(QuietCeladonButtonStyle())

            Spacer()

            HStack(spacing: 4) {
                toolbarIcon("arrow.uturn.backward", help: "撤销 (⌘Z)", disabled: !state.canUndo) {
                    state.undo()
                }
                toolbarIcon("arrow.uturn.forward", help: "重做 (⌘⇧Z)", disabled: !state.canRedo) {
                    state.redo()
                }
                toolbarIcon("trash", help: "清空全部遮罩", disabled: state.regions.isEmpty) {
                    clearAllRegionsWithConfirmation()
                }
            }

            Rectangle()
                .fill(NiuMaTheme.borderHairline)
                .frame(width: 0.75, height: 18)

            Button {
                state.togglePeekOriginal()
            } label: {
                HStack(spacing: 5) {
                    NiuMaIcon(
                        kind: .peekEye,
                        size: 15,
                        primary: state.isPeekingOriginal ? .white : NiuMaTheme.inkSecondary,
                        accent: state.isPeekingOriginal ? NiuMaTheme.alertButtonFill : NiuMaTheme.safeSemantic
                    )
                    Text(state.isPeekingOriginal ? "原图中" : "对比原图")
                        .font(.system(size: 12.5, weight: .medium))
                }
            }
            .buttonStyle(
                QuietCeladonButtonStyle(
                    isActive: state.isPeekingOriginal,
                    activeFill: NiuMaTheme.dangerSemantic,
                    activeForeground: .white
                )
            )

            // Strictly ONE Persimmon-Seal Hero CTA on the Editor Viewport
            Button {
                state.copyCleanImageToClipboard()
            } label: {
                HStack(spacing: 6) {
                    NiuMaIcon(kind: .cleanCopySeal, size: 15, primary: NiuMaTheme.elevatedSurface, accent: NiuMaTheme.alertButtonFill)
                    Text("复制防窥图")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
            }
            .buttonStyle(
                SculptedKeycapStyle(
                    variant: .persimmon,
                    cornerRadius: 10,
                    verticalPadding: 7,
                    horizontalPadding: 13
                )
            )
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .help("复制零残留纯净防窥图 (⌘⇧C)")
            .disabled(state.renderedImage == nil || state.isRenderingRedaction)

            // Glazed Porcelain Export Keycap
            Button {
                state.exportCleanImagePanel()
            } label: {
                HStack(spacing: 5) {
                    NiuMaIcon(kind: .exportFlat, size: 14.5, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.safeSemantic)
                    Text("导出")
                        .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                }
            }
            .buttonStyle(
                SculptedKeycapStyle(
                    variant: .porcelain,
                    cornerRadius: 10,
                    verticalPadding: 7,
                    horizontalPadding: 11
                )
            )
            .keyboardShortcut("s", modifiers: .command)
            .disabled(state.renderedImage == nil || state.isRenderingRedaction)

            toolbarIcon(
                state.showInspector ? "sidebar.right" : "sidebar.leading",
                help: "收起/展开右侧体检栏"
            ) {
                withAnimation(.easeOut(duration: 0.18)) {
                    state.showInspector.toggle()
                }
            }
        }
        .padding(.trailing, 14)
        .padding(.vertical, 10)
        .background(NiuMaTheme.inspectorSurface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(NiuMaTheme.borderHairline).frame(height: 0.75)
        }
    }

    // MARK: - Level 3: Frosted Porcelain-Glass Floating Style Dock (Zero Black Outline!)

    private var floatingStyleDock: some View {
        HStack(spacing: 6) {
            ForEach(RedactionStyle.allCases) { style in
                let isSelected = (state.selectedRegion?.style ?? state.activeStyle) == style
                Button {
                    state.applyStyleToSelectedOrDefault(style)
                } label: {
                    HStack(spacing: 7) {
                        StyleMiniSwatch(style: style)
                        HStack(spacing: 4) {
                            Text(shortStyleName(style))
                                .font(.system(size: 12, weight: isSelected ? .bold : .medium, design: .rounded))
                                .foregroundColor(isSelected ? NiuMaTheme.inkPrimary : NiuMaTheme.inkSecondary)
                            if style == .decoyMosaic {
                                Text("反杀")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(NiuMaTheme.alertInk)
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1.5)
                                    .background(NiuMaTheme.alertWash)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(NiuMaTheme.alertBorder, lineWidth: 0.6))
                            }
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isSelected ? NiuMaTheme.recessedSurface : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(isSelected ? NiuMaTheme.inkPrimary.opacity(0.18) : Color.clear, lineWidth: 0.9)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                .buttonStyle(.plain)
                .help(style.subtitle)
            }

            Rectangle()
                .fill(NiuMaTheme.borderHairline)
                .frame(width: 0.75, height: 20)
                .padding(.horizontal, 2)

            let pending = state.sensitiveUnredactedBlocks.count
            Button {
                state.redactAllSensitiveBlocks()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                    Text(state.isScanningOCR ? "识图中…" : (pending > 0 ? "智能码 \(pending)" : "智能码"))
                }
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundColor(pending > 0 ? .white : NiuMaTheme.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(pending > 0 ? NiuMaTheme.hardwareDark : NiuMaTheme.recessedSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .buttonStyle(.plain)
            .disabled(pending == 0)

            if state.selectedRegionID != nil && state.regions.count > 1 {
                Rectangle()
                    .fill(NiuMaTheme.borderHairline)
                    .frame(width: 0.75, height: 20)
                    .padding(.horizontal, 2)

                Button("统一套用") {
                    state.applyStyleToAll(state.selectedRegion?.style ?? state.activeStyle)
                    state.selectedRegionID = nil
                }
                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                .foregroundColor(NiuMaTheme.primaryAccent)
                .contentShape(Rectangle())
                .buttonStyle(.plain)
                .help("将画布上全部遮罩一键切换为当前模式")
            }

            Rectangle()
                .fill(NiuMaTheme.borderHairline)
                .frame(width: 0.75, height: 20)
                .padding(.horizontal, 2)

            HStack(spacing: 5) {
                Button {
                    state.setZoom(state.zoomScale - 0.15)
                } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(NiuMaTheme.recessedSurface)
                        .clipShape(Circle())
                }
                .contentShape(Rectangle())
                .buttonStyle(.plain)

                Button {
                    state.setZoom(1.0)
                } label: {
                    Text("\(Int(state.zoomScale * 100))%")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                        .frame(width: 38)
                }
                .contentShape(Rectangle())
                .buttonStyle(.plain)

                Button {
                    state.setZoom(state.zoomScale + 0.15)
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 10.5, weight: .semibold))
                        .frame(width: 22, height: 22)
                        .background(NiuMaTheme.recessedSurface)
                        .clipShape(Circle())
                }
                .contentShape(Rectangle())
                .buttonStyle(.plain)
            }
            .foregroundColor(NiuMaTheme.inkPrimary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .background(NiuMaTheme.elevatedSurface.opacity(0.86))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.92), NiuMaTheme.borderHairline],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.9
                )
        )
        .shadow(color: NiuMaTheme.shadowTint.opacity(0.13), radius: 18, y: 8)
        .shadow(color: NiuMaTheme.shadowTint.opacity(0.06), radius: 3, y: 1)
    }

    private func shortStyleName(_ style: RedactionStyle) -> String {
        switch style {
        case .decoyMosaic: return "牛马诱饵"
        case .zeroEntropyMosaic: return "零熵伪码"
        case .cleanMatte: return "极简纯色"
        case .niumaStamp: return "牛马封条"
        }
    }

    private func returnToWelcomePage() {
        if state.hasUnsavedChanges && !state.regions.isEmpty {
            let alert = NSAlert()
            alert.messageText = "当前已打码图片尚未复制或导出，确定放弃并返回欢迎页吗？"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "放弃并返回")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        state.resetEditorSession()
    }

    private func clearAllRegionsWithConfirmation() {
        if state.regions.count >= 2 {
            let alert = NSAlert()
            alert.messageText = "确定清空全部遮罩吗？"
            alert.alertStyle = .warning
            alert.addButton(withTitle: "取消")
            alert.addButton(withTitle: "清空")
            guard alert.runModal() == .alertSecondButtonReturn else { return }
        }
        state.clearAllRegions()
        state.showToast("已清空遮罩（可按 ⌘Z 撤销）")
    }

    private func toolbarIcon(_ systemName: String, help: String, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundColor(disabled ? NiuMaTheme.inkMuted.opacity(0.45) : NiuMaTheme.inkSecondary)
                .frame(width: 29, height: 29)
                .background(disabled ? Color.clear : NiuMaTheme.recessedSurface.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }
}
