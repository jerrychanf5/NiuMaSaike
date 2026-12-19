import SwiftUI
import AppKit

/// Entry point for 牛马赛克 (NiuMaSaike) native macOS application.
/// Combines a full Obsidian Studio Window + persistent macOS Menu Bar Extra (`MenuBarExtra`)
/// and native keyboard shortcuts (Cmd+V, Cmd+C, Cmd+O, Cmd+S, Cmd+Z, Cmd+Shift+4, Backspace).
@main
struct NiuMaSaikeApp: App {
    @MainActor private static var didRegisterGlobalHotKey = false
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("牛马赛克 · NiuMaSaike", id: "main-studio") {
            MainEditorView(state: appState)
                .onAppear {
                    configureAppAppearance()
                    wireAppCallbacksAndHotKey()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 760)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("全局原位截屏打码") {
                    appState.captureFromScreen()
                }

                Button("打开本地图片…") {
                    appState.openImagePanel()
                }
                .keyboardShortcut("o", modifiers: .command)

                Button("加载内置体验样图") {
                    appState.loadDemoSample()
                }
                .keyboardShortcut("d", modifiers: [.command, .shift])

                Divider()

                Button("导出纯净无元数据图片…") {
                    appState.exportCleanImagePanel()
                }
                .keyboardShortcut("s", modifiers: .command)
                .disabled(appState.renderedImage == nil)
            }

            CommandGroup(replacing: .undoRedo) {
                Button("撤销打码") {
                    appState.undo()
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!appState.canUndo)

                Button("重做打码") {
                    appState.redo()
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!appState.canRedo)
            }

            CommandGroup(replacing: .pasteboard) {
                Button("粘贴剪贴板图片") {
                    if !(NSApp.keyWindow?.firstResponder is NSText) {
                        appState.importFromClipboard()
                    } else {
                        NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                    }
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("复制零残留纯净图片") {
                    appState.copyCleanImageToClipboard()
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .disabled(appState.renderedImage == nil)

                Divider()

                Button("删除选中遮罩") {
                    if NSApp.keyWindow?.firstResponder is NSText {
                        NSApp.sendAction(#selector(NSResponder.deleteBackward(_:)), to: nil, from: nil)
                    } else {
                        appState.deleteSelectedRegion()
                    }
                }
                .keyboardShortcut(.delete, modifiers: [])
            }
        }

        // Persistent macOS Menu Bar Resident Entry
        MenuBarExtra {
            MenuBarPopoverView(state: appState) {
                NSApp.unhide(nil)
                NSApp.activate(ignoringOtherApps: true)
                openWindow(id: "main-studio")
            }
            .onAppear {
                wireAppCallbacksAndHotKey()
            }
        } label: {
            Label("牛马赛克", systemImage: "shield.lefthalf.filled")
        }
        .menuBarExtraStyle(.window)
    }

    private func wireAppCallbacksAndHotKey() {
        let state = appState
        appDelegate.appState = appState
        appDelegate.reopenMainWindow = { openWindow(id: "main-studio") }
        state.openMainStudioWindow = {
            NSApp.unhide(nil)
            NSApp.activate(ignoringOtherApps: true)
            openWindow(id: "main-studio")
        }
        if !Self.didRegisterGlobalHotKey {
            Self.didRegisterGlobalHotKey = true
            GlobalHotKeyManager.shared.registerCaptureHotKey {
                state.captureFromScreen()
            }
        }
    }

    private func configureAppAppearance() {
        NSApp.setActivationPolicy(.regular)
        if let appIcon = AssetLoader.loadNSImage(named: "AppIcon-1024") {
            NSApp.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var appState: AppState?
    var reopenMainWindow: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if let appIcon = AssetLoader.loadNSImage(named: "AppIcon-1024") {
            NSApp.applicationIconImage = appIcon
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // Stay resident in the macOS Menu Bar when the main studio window is closed!
        return false
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { reopenMainWindow?() }
        NSApp.activate(ignoringOtherApps: true)
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let s = appState, s.sourceImage != nil, s.hasUnsavedChanges, !s.regions.isEmpty else {
            return .terminateNow
        }
        let alert = NSAlert()
        alert.messageText = "放弃未导出修改？"
        alert.informativeText = "当前图片仍有未导出的遮罩修改。"
        alert.addButton(withTitle: "放弃修改")
        alert.addButton(withTitle: "取消")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }
}
