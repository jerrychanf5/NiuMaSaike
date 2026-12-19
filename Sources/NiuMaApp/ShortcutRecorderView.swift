import SwiftUI
import AppKit
import Carbon.HIToolbox

/// Observable controller for interactive macOS shortcut recording without relying on `@State` macros.
@MainActor
final class ShortcutRecorderController: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var validationHint: String?

    private var keyMonitor: Any?
    private var clearHintTask: Task<Void, Never>?
    private var pauseToken: UUID?
    private var notificationObservers: [NSObjectProtocol] = []

    func toggleRecording() {
        if isRecording {
            stopRecording(resumeHotKey: true)
        } else {
            startRecording()
        }
    }

    func startRecording() {
        stopRecording(resumeHotKey: false)
        isRecording = true
        validationHint = nil
        pauseToken = GlobalHotKeyManager.shared.beginRecordingPause()
        let center = NotificationCenter.default
        notificationObservers = [
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.stopRecording(resumeHotKey: true) } },
            center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.stopRecording(resumeHotKey: true) } },
            center.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in Task { @MainActor in self?.stopRecording(resumeHotKey: true) } }
        ]

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }

            // ESC cancels recording cleanly
            if event.keyCode == UInt16(kVK_Escape) {
                self.stopRecording(resumeHotKey: true)
                return nil
            }

            if let combo = HotKeyShortcut.from(event: event) {
                self.stopRecording(resumeHotKey: false)
                _ = GlobalHotKeyManager.shared.updateShortcut(combo)
                return nil
            } else {
                // Ignore pure modifier keys quietly; show helpful tip on bare letters
                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                if !flags.contains(.command) && !flags.contains(.option) && !flags.contains(.control) {
                    self.showTemporaryHint("请搭配 ⌘ / ⌥ / ⌃ 或按 F1–F12")
                }
                return nil
            }
        }
    }

    func stopRecording(resumeHotKey: Bool) {
        if let m = keyMonitor {
            NSEvent.removeMonitor(m)
            keyMonitor = nil
        }
        notificationObservers.forEach { NotificationCenter.default.removeObserver($0) }; notificationObservers.removeAll()
        isRecording = false
        if let token = pauseToken { pauseToken = nil; GlobalHotKeyManager.shared.endRecordingPause(token) }
    }

    private func showTemporaryHint(_ text: String) {
        clearHintTask?.cancel()
        validationHint = text
        clearHintTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled {
                self.validationHint = nil
            }
        }
    }
}

/// Compact Celadon Studio & Persimmon Seal shortcut recorder pill.
/// Works identically in the Menu Bar popover and on the Welcome / Main Studio views.
struct ShortcutRecorderControl: View {
    @ObservedObject var hotKeyManager = GlobalHotKeyManager.shared
    @StateObject private var recorder = ShortcutRecorderController()

    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                if !compact {
                    Image(systemName: "keyboard")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                    Text("全局截屏快捷键")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(NiuMaTheme.inkSecondary)
                    Spacer()
                }

                Button {
                    recorder.toggleRecording()
                } label: {
                    HStack(spacing: 5) {
                        if recorder.isRecording {
                            Circle()
                                .fill(NiuMaTheme.primaryAccent)
                                .frame(width: 6, height: 6)
                            Text("按下新快捷键…")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(NiuMaTheme.primaryAccent)
                        } else {
                            Text(hotKeyManager.displayShortcut)
                                .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                .foregroundColor(NiuMaTheme.inkPrimary)
                            Text("修改")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(NiuMaTheme.inkMuted)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(
                        recorder.isRecording
                            ? NiuMaTheme.primaryAccentWash
                            : NiuMaTheme.elevatedSurface
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(
                                recorder.isRecording ? NiuMaTheme.primaryAccent : NiuMaTheme.borderHairline,
                                lineWidth: recorder.isRecording ? 1.25 : 0.75
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("点击后直接按下你顺手的快捷键（例如 ⌥⇧A、⌃⌘X 或 F1），按 ESC 取消")

                if !hotKeyManager.currentShortcut.isDefault && !recorder.isRecording {
                    Button {
                        _ = hotKeyManager.resetToDefault()
                    } label: {
                        Text("恢复默认")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(NiuMaTheme.inkMuted)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("恢复为默认全局快捷键 ⌥⇧A")
                }
            }

            if let hint = recorder.validationHint {
                Text(hint)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(NiuMaTheme.primaryAccent)
            } else if let note = hotKeyManager.statusNote {
                Text(note)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(hotKeyManager.statusIsError ? NiuMaTheme.primaryAccent : NiuMaTheme.safeInk)
            }
        }
        .onDisappear {
            recorder.stopRecording(resumeHotKey: true)
        }
    }
}
