import AppKit
import Carbon

/// A global keyboard shortcut from a short list, so it needs no recorder and no permission:
/// Carbon's `RegisterEventHotKey` works without Accessibility or Input Monitoring.
enum HotkeyChoice: String, Codable, CaseIterable, Identifiable {
    case off, controlOptionCommand, optionCommand, controlOption
    var id: Self { self }

    var modifiers: UInt32 {
        switch self {
        case .off: 0
        case .controlOptionCommand: UInt32(controlKey | optionKey | cmdKey)
        case .optionCommand: UInt32(optionKey | cmdKey)
        case .controlOption: UInt32(controlKey | optionKey)
        }
    }

    /// "⌃⌥⌘K" for the given key.
    func title(key: String) -> String {
        switch self {
        case .off: String(localized: "Off")
        case .controlOptionCommand: "⌃⌥⌘" + key
        case .optionCommand: "⌥⌘" + key
        case .controlOption: "⌃⌥" + key
        }
    }
}

/// The two actions a shortcut can start, each on its own key.
enum HotkeyAction: UInt32, CaseIterable {
    case openWindow = 1, togglePause = 2

    /// Virtual key code: the key's position, so K stays K on AZERTY and QWERTZ.
    var keyCode: UInt32 { self == .openWindow ? UInt32(kVK_ANSI_K) : UInt32(kVK_ANSI_P) }
    var key: String { self == .openWindow ? "K" : "P" }
}

@MainActor
final class Hotkeys {
    static let shared = Hotkeys()
    var onPress: ((HotkeyAction) -> Void)?
    private var refs: [HotkeyAction: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?

    /// Registers `choice` for `action`, replacing what it had. Returns false when another app
    /// already owns that combination.
    @discardableResult
    func set(_ choice: HotkeyChoice, for action: HotkeyAction) -> Bool {
        if let ref = refs.removeValue(forKey: action) { UnregisterEventHotKey(ref) }
        guard choice != .off else { return true }
        installHandler()
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4B435244 /* "KCRD" */), id: action.rawValue)
        let status = RegisterEventHotKey(action.keyCode, choice.modifiers, id, GetApplicationEventTarget(), 0, &ref)
        guard status == noErr, let ref else { return false }
        refs[action] = ref
        return true
    }

    private func installHandler() {
        guard handler == nil else { return }
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                           nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            guard status == noErr, let action = HotkeyAction(rawValue: id.id) else { return status }
            DispatchQueue.main.async { MainActor.assumeIsolated { Hotkeys.shared.onPress?(action) } }
            return noErr
        }, 1, &spec, nil, &handler)
    }
}
