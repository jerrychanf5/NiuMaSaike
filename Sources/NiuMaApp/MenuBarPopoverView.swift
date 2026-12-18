import SwiftUI
import AppKit

/// Harmonized Celadon Studio & Persimmon Seal Menu Bar Popover.
struct MenuBarPopoverView: View {
    @ObservedObject var state: AppState
    @ObservedObject private var hotKeyManager = GlobalHotKeyManager.shared
    let onOpenMainWindow: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let icon = AssetLoader.loadNSImage(named: "AppIcon-1024") {
                    Image(nsImage: icon)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("牛马赛克")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(NiuMaTheme.inkPrimary)
                    Text("像素原地超度 · 0 bit 泄露")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(NiuMaTheme.safeInk)
                }
                Spacer()
            }

            Rectangle().fill(NiuMaTheme.borderHairline).frame(height: 0.75)

            VStack(spacing: 7) {
                Button {
                    // Launch seamless full-screen in-place overlay directly without flashing main window
                    state.captureFromScreen()
                } label: {
                    HStack {
                        NiuMaIcon(kind: .captureCrop, size: 15, primary: NiuMaTheme.elevatedSurface, accent: NiuMaTheme.alertButtonFill)
                        Text("咔嚓截屏并原位打码")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                        Spacer()
                        Text(hotKeyManager.displayShortcut)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .opacity(0.90)
                    }
                }
                .buttonStyle(
                    SculptedKeycapStyle(
                        variant: .persimmon,
                        cornerRadius: 10,
                        verticalPadding: 9,
                        horizontalPadding: 12
                    )
                )

                if !ScreenCaptureService.hasScreenRecordingPermission {
                    Button {
                        ScreenCaptureService.requestScreenRecordingPermission()
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        Text("未开启屏幕录制权限 · 点此开启")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(NiuMaTheme.alertInk)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                    .buttonStyle(.plain)
                    .help("打开系统设置以开启屏幕录制权限")
                }

                quickRow(iconKind: .pasteBoard, accent: NiuMaTheme.primaryAccent, title: "粘贴剪贴板图片", shortcut: "") {
                    onOpenMainWindow()
                    state.importFromClipboard()
                }
                quickRow(iconKind: .sparkDemo, accent: NiuMaTheme.safeSemantic, title: "3 秒试玩持仓样图", shortcut: "DEMO") {
                    onOpenMainWindow()
                    state.loadDemoSample()
                }
                quickRow(iconKind: .shieldSPlus, accent: NiuMaTheme.safeSemantic, title: "打开主编辑窗口", shortcut: "") {
                    onOpenMainWindow()
                }
            }

            Rectangle().fill(NiuMaTheme.borderHairline).frame(height: 0.75)

            ShortcutRecorderControl()

            Rectangle().fill(NiuMaTheme.borderHairline).frame(height: 0.75)

            HStack {
                Text("已保护 \(state.totalProtectedCount) 张图片")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(NiuMaTheme.inkMuted)
                Spacer()
                Button("退出") {
                    state.requestQuitApplication()
                }
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(NiuMaTheme.inkSecondary)
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 296)
        .background(NiuMaTheme.inspectorSurface)
        .tint(NiuMaTheme.safeSemantic)
        .preferredColorScheme(.light)
    }

    private func quickRow(
        iconKind: NiuMaIconKind,
        accent: Color,
        title: String,
        shortcut: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                NiuMaIcon(kind: iconKind, size: 14.5, primary: NiuMaTheme.inkSecondary, accent: accent)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundColor(NiuMaTheme.inkPrimary)
                Spacer()
                if !shortcut.isEmpty {
                    Text(shortcut)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundColor(NiuMaTheme.inkMuted)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(NiuMaTheme.recessedSurface.opacity(0.8))
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}
