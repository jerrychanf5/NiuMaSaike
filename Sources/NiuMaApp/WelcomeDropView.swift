import SwiftUI
import UniformTypeIdentifiers

/// Gallery-grade Celadon Studio & Persimmon Seal Welcome Stage for 牛马赛克 (NiuMaSaike).
/// Warm porcelain radial halo elevates the 3D ceramic ox on an atmospheric mineral celadon-mist backdrop.
/// Strictly ONE Persimmon-Seal Hero CTA + Glazed Porcelain secondary CTA + quiet celadon-mist utility pills.
struct WelcomeDropView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var hotKeyManager = GlobalHotKeyManager.shared

    var body: some View {
        ZStack {
            // Level 0: Mineral Celadon-Mist Studio Backdrop
            NiuMaTheme.canvasStage.ignoresSafeArea()

            // Subtle drafting micro-dot texture
            Canvas { context, size in
                let step: CGFloat = 26
                var path = Path()
                var x: CGFloat = 13
                while x < size.width {
                    var y: CGFloat = 13
                    while y < size.height {
                        path.addEllipse(in: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                        y += step
                    }
                    x += step
                }
                context.fill(path, with: .color(NiuMaTheme.canvasGridDot.opacity(0.55)))
            }
            .ignoresSafeArea()

            // Subtle warm-celadon ambient glow (harmonized with mascot ceramic backdrop, zero circular seam)
            RadialGradient(
                colors: [
                    NiuMaTheme.stageHalo.opacity(0.45),
                    Color.clear
                ],
                center: UnitPoint(x: 0.34, y: 0.48),
                startRadius: 40,
                endRadius: 340
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer(minLength: 32)

                // Editorial two-column studio centerpiece
                HStack(spacing: 52) {
                    // Left: 3D Ceramic Ox Mascot floating naturally in gallery halo
                    ZStack(alignment: .bottomTrailing) {
                        if let mascot = AssetLoader.loadNSImage(named: "WelcomeMascot") ?? AssetLoader.loadNSImage(named: "AppIcon-1024") {
                            Image(nsImage: mascot)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: 292, height: 292)
                                .shadow(color: NiuMaTheme.shadowTint.opacity(0.11), radius: 26, y: 14)
                        } else {
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .fill(NiuMaTheme.elevatedSurface)
                                .frame(width: 248, height: 248)
                                .overlay(
                                    Image(systemName: "shield.lefthalf.filled")
                                        .font(.system(size: 72, weight: .bold))
                                        .foregroundColor(NiuMaTheme.primaryAccent)
                                )
                        }

                        // Frosted porcelain seal pill (zero thick black cartoon outline!)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(NiuMaTheme.safeSemantic)
                                .frame(width: 7.5, height: 7.5)
                            Text("0.00 bit 残留")
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundColor(NiuMaTheme.inkPrimary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6.5)
                        .background(NiuMaTheme.elevatedSurface.opacity(0.94))
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.95), NiuMaTheme.borderHairline],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.9
                                )
                        )
                        .shadow(color: NiuMaTheme.shadowTint.opacity(0.11), radius: 12, y: 5)
                        .offset(x: -14, y: -16)
                    }

                    // Right: Refined Typography + Strictly ONE Persimmon Hero CTA
                    VStack(alignment: .leading, spacing: 22) {
                        VStack(alignment: .leading, spacing: 11) {
                            // Harmonized translucent ceramic glaze chips
                            HStack(spacing: 8) {
                                Text("专治 GPT-6.3 偷窥狂")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(NiuMaTheme.alertInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4.5)
                                    .background(NiuMaTheme.alertWash)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(NiuMaTheme.alertBorder, lineWidth: 0.75))

                                Text("100% 本地离线")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(NiuMaTheme.safeInk)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4.5)
                                    .background(NiuMaTheme.safeWash)
                                    .clipShape(Capsule())
                                    .overlay(Capsule().strokeBorder(NiuMaTheme.safeBorder, lineWidth: 0.75))
                            }

                            Text("牛马赛克")
                                .font(.system(size: 44, weight: .bold, design: .rounded))
                                .tracking(-0.8)
                                .foregroundColor(NiuMaTheme.inkPrimary)

                            Text("像素原地超度，不留一丝马脚。\n还能植入「牛马诱饵码」，让暴力破译的 AI 算到怀疑人生。")
                                .font(.system(size: 14.5, weight: .regular))
                                .foregroundColor(NiuMaTheme.inkSecondary)
                                .lineSpacing(5)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        // Hero Persimmon Keycap + Glazed Porcelain Secondary Keycap
                        HStack(spacing: 12) {
                            Button {
                                state.captureFromScreen()
                            } label: {
                                HStack(spacing: 9) {
                                    NiuMaIcon(kind: .captureCrop, size: 17, primary: NiuMaTheme.elevatedSurface, accent: NiuMaTheme.alertButtonFill)
                                    Text("咔嚓截屏打码")
                                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                                    Text(hotKeyManager.displayShortcut)
                                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.white.opacity(0.20))
                                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                                }
                            }
                            .buttonStyle(
                                SculptedKeycapStyle(
                                    variant: .persimmon,
                                    cornerRadius: 12,
                                    verticalPadding: 12,
                                    horizontalPadding: 19
                                )
                            )

                            Button {
                                state.loadDemoSample()
                            } label: {
                                HStack(spacing: 7) {
                                    NiuMaIcon(kind: .sparkDemo, size: 15, primary: NiuMaTheme.inkPrimary, accent: NiuMaTheme.safeSemantic)
                                    Text("3 秒试玩样图")
                                        .font(.system(size: 14.5, weight: .semibold, design: .rounded))
                                }
                            }
                            .buttonStyle(
                                SculptedKeycapStyle(
                                    variant: .porcelain,
                                    cornerRadius: 12,
                                    verticalPadding: 12,
                                    horizontalPadding: 16
                                )
                            )
                        }

                        // Quiet recessed celadon-mist utility pills (bespoke duotone studio marks!)
                        HStack(spacing: 10) {
                            Button {
                                state.importFromClipboard()
                            } label: {
                                HStack(spacing: 6) {
                                    NiuMaIcon(kind: .pasteBoard, size: 15, primary: NiuMaTheme.inkSecondary, accent: NiuMaTheme.primaryAccent)
                                    Text("粘贴剪贴板")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(NiuMaTheme.inkPrimary)
                                    Text("⌘V")
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(NiuMaTheme.inkMuted)
                                }
                            }
                            .buttonStyle(QuietCeladonButtonStyle(verticalPadding: 8, horizontalPadding: 13))

                            Button {
                                state.openImagePanel()
                            } label: {
                                HStack(spacing: 6) {
                                    NiuMaIcon(kind: .folderImage, size: 15, primary: NiuMaTheme.inkSecondary, accent: NiuMaTheme.safeSemantic)
                                    Text("打开本地图")
                                        .font(.system(size: 13, weight: .medium))
                                        .foregroundColor(NiuMaTheme.inkPrimary)
                                    Text("⌘O")
                                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                        .foregroundColor(NiuMaTheme.inkMuted)
                                }
                            }
                            .buttonStyle(QuietCeladonButtonStyle(verticalPadding: 8, horizontalPadding: 13))
                        }

                        // Inline global shortcut customizer pill
                        ShortcutRecorderControl()
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(NiuMaTheme.recessedSurface.opacity(0.75))
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(NiuMaTheme.borderHairline.opacity(0.8), lineWidth: 0.75)
                            )
                            .frame(maxWidth: 320, alignment: .leading)

                        if !ScreenCaptureService.hasScreenRecordingPermission {
                            Button {
                                ScreenCaptureService.requestScreenRecordingPermission()
                                if let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                                    NSWorkspace.shared.open(settingsURL)
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "lock.shield")
                                        .font(.system(size: 12, weight: .medium))
                                    Text("尚未授予屏幕录制权限 · 点此前往系统设置开启")
                                        .font(.system(size: 12, weight: .medium))
                                }
                                .foregroundColor(NiuMaTheme.alertInk)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(NiuMaTheme.alertWash)
                                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(NiuMaTheme.alertBorder, lineWidth: 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                            .frame(maxWidth: 320, alignment: .leading)
                        }
                    }
                    .frame(maxWidth: 440, alignment: .leading)
                }
                .padding(.horizontal, 48)

                Spacer(minLength: 28)

                // Serene glazed dropzone pill
                HStack(spacing: 9) {
                    Image(systemName: state.isWelcomeDropTargeted ? "arrow.down.circle.fill" : "hand.draw")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundColor(state.isWelcomeDropTargeted ? NiuMaTheme.primaryAccent : NiuMaTheme.inkSecondary)
                    Text(
                        state.isWelcomeDropTargeted
                            ? "松手！立刻进入零源熵青瓷工坊"
                            : "也可以直接将微信聊天、股票持仓或快递截图拖入窗口"
                    )
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(state.isWelcomeDropTargeted ? NiuMaTheme.primaryAccent : NiuMaTheme.inkSecondary)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10.5)
                .background(
                    Capsule()
                        .fill(state.isWelcomeDropTargeted ? NiuMaTheme.primaryAccentWash : NiuMaTheme.elevatedSurface.opacity(0.84))
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            state.isWelcomeDropTargeted ? NiuMaTheme.primaryAccent : NiuMaTheme.borderHairline,
                            style: StrokeStyle(lineWidth: 1.2, dash: [5, 4])
                        )
                )
                .padding(.bottom, 34)
            }
        }
        .onDrop(of: [UTType.fileURL, UTType.image], isTargeted: $state.isWelcomeDropTargeted) { providers in
            state.handleDrop(providers: providers)
        }
    }
}
