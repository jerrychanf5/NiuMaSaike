import Foundation
import AppKit
import Carbon.HIToolbox

/// Serializable representation of a macOS global keyboard shortcut.
struct HotKeyShortcut: Codable, Equatable, Sendable {
    let keyCode: UInt32
    let carbonModifiers: UInt32

    /// Default conflict-free shortcut: Option + Shift + A (`⌥⇧A`).
    static let defaultCapture = HotKeyShortcut(
        keyCode: UInt32(kVK_ANSI_A),
        carbonModifiers: UInt32(optionKey | shiftKey)
    )

    /// Official macOS HIG modifier order: ⌃ ⌥ ⇧ ⌘ + Key.
    var displayString: String {
        var parts = ""
        if (carbonModifiers & UInt32(controlKey)) != 0 { parts += "⌃" }
        if (carbonModifiers & UInt32(optionKey)) != 0 { parts += "⌥" }
        if (carbonModifiers & UInt32(shiftKey)) != 0 { parts += "⇧" }
        if (carbonModifiers & UInt32(cmdKey)) != 0 { parts += "⌘" }
        parts += Self.keyLabel(for: keyCode)
        return parts
    }

    var isDefault: Bool {
        self == Self.defaultCapture
    }

    var isValidForRegistration: Bool {
        let legal = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        let modsValid = (carbonModifiers & ~legal) == 0
        let function = Self.functionKeyLabels[keyCode] != nil
        let nonModifier = Self.keyLabel(for: keyCode) != "?" && ![UInt32(kVK_Command), UInt32(kVK_Shift), UInt32(kVK_Option), UInt32(kVK_Control)].contains(keyCode)
        return modsValid && nonModifier && (function || (carbonModifiers & UInt32(cmdKey | optionKey | controlKey)) != 0) && !displayString.isEmpty
    }

    /// Converts an AppKit `.keyDown` event into a valid global shortcut, or returns `nil` if invalid
    /// (e.g., bare letter without modifiers, ESC, or modifier-only press).
    static func from(event: NSEvent) -> HotKeyShortcut? {
        let code = UInt32(event.keyCode)
        // Reject ESC / Tab / Delete / Return / pure modifier keys
        let forbidden: Set<UInt32> = [
            UInt32(kVK_Escape), UInt32(kVK_Tab), UInt32(kVK_Return),
            UInt32(kVK_Delete), UInt32(kVK_ForwardDelete),
            UInt32(kVK_Command), UInt32(kVK_RightCommand),
            UInt32(kVK_Shift), UInt32(kVK_RightShift),
            UInt32(kVK_Option), UInt32(kVK_RightOption),
            UInt32(kVK_Control), UInt32(kVK_RightControl),
            UInt32(kVK_CapsLock), UInt32(kVK_Function)
        ]
        guard !forbidden.contains(code) else { return nil }

        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        var carbonMods: UInt32 = 0
        if flags.contains(.command) { carbonMods |= UInt32(cmdKey) }
        if flags.contains(.option)  { carbonMods |= UInt32(optionKey) }
        if flags.contains(.shift)   { carbonMods |= UInt32(shiftKey) }
        if flags.contains(.control) { carbonMods |= UInt32(controlKey) }

        let isFunctionKey = Self.functionKeyLabels[code] != nil
        let hasPrimaryModifier = (carbonMods & UInt32(cmdKey | optionKey | controlKey)) != 0

        // Require either Cmd/Opt/Ctrl modifier OR a dedicated F1-F12 function key so typing never breaks!
        guard isFunctionKey || hasPrimaryModifier else {
            return nil
        }

        // Only accept keys we can clearly display
        guard Self.keyLabel(for: code) != "?" else { return nil }

        return HotKeyShortcut(keyCode: code, carbonModifiers: carbonMods)
    }

    private static let functionKeyLabels: [UInt32: String] = [
        UInt32(kVK_F1): "F1",   UInt32(kVK_F2): "F2",   UInt32(kVK_F3): "F3",   UInt32(kVK_F4): "F4",
        UInt32(kVK_F5): "F5",   UInt32(kVK_F6): "F6",   UInt32(kVK_F7): "F7",   UInt32(kVK_F8): "F8",
        UInt32(kVK_F9): "F9",   UInt32(kVK_F10): "F10", UInt32(kVK_F11): "F11", UInt32(kVK_F12): "F12"
    ]

    static func keyLabel(for keyCode: UInt32) -> String {
        if let f = functionKeyLabels[keyCode] { return f }
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_Space: return "Space"
        case kVK_ANSI_Minus: return "-"
        case kVK_ANSI_Equal: return "="
        case kVK_ANSI_LeftBracket: return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Semicolon: return ";"
        case kVK_ANSI_Quote: return "'"
        case kVK_ANSI_Comma: return ","
        case kVK_ANSI_Period: return "."
        case kVK_ANSI_Slash: return "/"
        case kVK_ANSI_Backslash: return "\\"
        case kVK_ANSI_Grave: return "`"
        default: return "?"
        }
    }
}

/// System-wide customizable global hotkey manager using native macOS Carbon `RegisterEventHotKey`.
/// Works from ANY frontmost application (WeChat, Chrome, Feishu, Obsidian, Finder)
/// WITHOUT requiring Accessibility permission prompts.
@MainActor
final class GlobalHotKeyManager: ObservableObject {
    static let shared = GlobalHotKeyManager()

    private static let defaultsKey = "com.niumasaike.globalCaptureShortcut.v1"

    @Published private(set) var currentShortcut: HotKeyShortcut
    @Published var statusNote: String?
    @Published var statusIsError: Bool = false
    @Published private(set) var isHotKeyActive: Bool = false

    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (@MainActor () -> Void)?
    private var activePauseTokens: Set<UUID> = []
    private var registeredHotKeyID: UInt32 = 1
    private var lastTriggerTime: CFAbsoluteTime = 0
    private var noteClearTask: Task<Void, Never>?

    private init() {
        if let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
           let saved = try? JSONDecoder().decode(HotKeyShortcut.self, from: data), saved.isValidForRegistration {
            self.currentShortcut = saved
        } else {
            self.currentShortcut = .defaultCapture
            UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
        }
    }

    var displayShortcut: String {
        currentShortcut.displayString
    }

    /// Registers the persisted (or default `⌥⇧A`) global shortcut across macOS.
    @discardableResult
    func registerCaptureHotKey(handler: @escaping @MainActor () -> Void) -> Bool {
        self.onTrigger = handler
        if !activePauseTokens.isEmpty { return isHotKeyActive }
        ensureEventHandlerInstalled()
        return bindCarbonHotKey(currentShortcut)
    }

    /// Temporarily unregisters the active Carbon hotkey while the user is recording a new key combo
    /// so pressing the current shortcut does not fire capture mid-recording.
    func beginRecordingPause() -> UUID {
        let token = UUID(); activePauseTokens.insert(token)
        if activePauseTokens.count == 1, let ref = hotKeyRef { UnregisterEventHotKey(ref); hotKeyRef = nil; isHotKeyActive = false }
        return token
    }
    func endRecordingPause(_ token: UUID) {
        activePauseTokens.remove(token)
        if activePauseTokens.isEmpty { isHotKeyActive = bindCarbonHotKey(currentShortcut) }
    }
    func pauseForRecording() { _ = beginRecordingPause() }
    func resumeAfterRecording() {
        guard !activePauseTokens.isEmpty else { return }
        activePauseTokens.removeAll(); isHotKeyActive = bindCarbonHotKey(currentShortcut)
    }

    /// Updates and persists the user's custom global shortcut with automatic conflict rollback.
    @discardableResult
    func updateShortcut(_ newShortcut: HotKeyShortcut) -> Bool {
        let previous = currentShortcut
        activePauseTokens.removeAll()
        ensureEventHandlerInstalled()

        if bindCarbonHotKey(newShortcut) {
            currentShortcut = newShortcut
            if let encoded = try? JSONEncoder().encode(newShortcut) {
                UserDefaults.standard.set(encoded, forKey: Self.defaultsKey)
            }
            showTransientStatus("已设为 \(newShortcut.displayString)", isError: false)
            return true
        } else {
            // Conflict with macOS system or another app -> cleanly restore previous working shortcut
            let restored = bindCarbonHotKey(previous)
            isHotKeyActive = restored
            showTransientStatus("\(newShortcut.displayString) 已被系统占用，请换一组", isError: true)
            return false
        }
    }

    @discardableResult
    func resetToDefault() -> Bool {
        updateShortcut(.defaultCapture)
    }

    func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        isHotKeyActive = false
        onTrigger = nil
    }

    private func ensureEventHandlerInstalled() {
        guard eventHandlerRef == nil else { return }
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ -> OSStatus in
                var hotKeyID = EventHotKeyID()
                let size = MemoryLayout<EventHotKeyID>.size
                guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(kEventParamDirectObject), nil, size, nil, &hotKeyID) == noErr,
                      hotKeyID.signature == OSType(0x4E4D_534B), hotKeyID.id == GlobalHotKeyManager.shared.registeredHotKeyID else { return noErr }
                Task { @MainActor in
                    GlobalHotKeyManager.shared.handleHotKeyPressed()
                }
                return noErr
            },
            1,
            &eventType,
            nil,
            &eventHandlerRef
        )
        if status != noErr { eventHandlerRef = nil }
    }

    @discardableResult
    private func bindCarbonHotKey(_ shortcut: HotKeyShortcut) -> Bool {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        // Four-char signature 'NMSK' (NiuMaSaiKe)
        let signature: OSType = 0x4E4D_534B
        let hotKeyID = EventHotKeyID(signature: signature, id: 1)

        let regStatus = RegisterEventHotKey(
            shortcut.keyCode,
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        isHotKeyActive = regStatus == noErr
        return regStatus == noErr
    }

    private func handleHotKeyPressed() {
        guard activePauseTokens.isEmpty else { return }
        let now = CFAbsoluteTimeGetCurrent(); guard now - lastTriggerTime >= 0.25 else { return }; lastTriggerTime = now
        onTrigger?()
    }

    private func showTransientStatus(_ message: String, isError: Bool) {
        noteClearTask?.cancel()
        statusNote = message
        statusIsError = isError
        noteClearTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            if !Task.isCancelled {
                self.statusNote = nil
            }
        }
    }
}
