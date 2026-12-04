import Foundation

/// Labels for HID Keyboard/Keypad page (0x07) usages, per the USB HID Usage Tables 1.5, section 10.
public enum KeyNames {
    /// Characters the active keyboard layout puts on character keys (AZERTY, QWERTZ, Dvorak…),
    /// by HID usage. Set by the app; empty means US positions. Main thread only.
    nonisolated(unsafe) public static var layoutLabels: [UInt16: String] = [:]

    /// The label stored in statistics (shortcut names): the layout's character for character keys,
    /// English names for the rest. `displayName` turns those names into the user's language.
    public static func label(_ usage: UInt16) -> String {
        if let l = layoutLabels[usage], !l.isEmpty { return l }
        switch usage {
        case 0x04...0x1D: return String(UnicodeScalar(UInt8(0x41 + usage - 0x04)))   // A-Z
        case 0x1E...0x26: return String(usage - 0x1D)                                   // 1-9
        case 0x27: return "0"
        case 0x3A...0x45: return "F\(usage - 0x39)"                                     // F1-F12
        case 0x68...0x73: return "F\(usage - 0x68 + 13)"                                // F13-F24
        case 0x59...0x61: return "Num\(usage - 0x58)"
        case 0x62: return "Num0"
        default: return named[usage] ?? String(format: "0x%02X", usage)
        }
    }

    static let named: [UInt16: String] = [
        0x28: "Return", 0x29: "Esc", 0x2A: "Delete", 0x2B: "Tab", 0x2C: "Space",
        0x2D: "-", 0x2E: "=", 0x2F: "[", 0x30: "]", 0x31: "\\", 0x32: "#", 0x33: ";",
        0x34: "'", 0x35: "`", 0x36: ",", 0x37: ".", 0x38: "/", 0x39: "Caps Lock",
        0x46: "Print", 0x47: "Scroll", 0x48: "Pause", 0x49: "Insert", 0x4A: "Home",
        0x4B: "Page Up", 0x4C: "Fwd Del", 0x4D: "End", 0x4E: "Page Down",
        0x4F: "→", 0x50: "←", 0x51: "↓", 0x52: "↑", 0x53: "Num Lock",
        0x54: "Num/", 0x55: "Num*", 0x56: "Num-", 0x57: "Num+", 0x58: "Enter", 0x63: "Num.",
        0x64: "ISO \\", 0x65: "Menu", 0x67: "Num=",
        0x7F: "Mute", 0x80: "Vol+", 0x81: "Vol-",
        0x87: "JIS ろ", 0x88: "かな", 0x89: "¥", 0x8A: "変換", 0x8B: "無変換",
        0x90: "Lang1", 0x91: "Lang2",
        0xE0: "L Ctrl", 0xE1: "L Shift", 0xE2: "L Option", 0xE3: "L Cmd",
        0xE4: "R Ctrl", 0xE5: "R Shift", 0xE6: "R Option", 0xE7: "R Cmd",
    ]

    /// How the user reads a key's name, in their language.
    public static func displayName(_ usage: UInt16) -> String {
        guard let english = named[usage], layoutLabels[usage] == nil else { return label(usage) }
        return localizedName(english) ?? english
    }

    /// A stored shortcut label ("⌘Space", "⌃⇧Tab") in the user's language.
    public static func displayShortcut(_ stored: String) -> String {
        for english in named.values.sorted(by: { $0.count > $1.count }) where stored.hasSuffix(english) {
            guard let local = localizedName(english) else { break }
            return String(stored.dropLast(english.count)) + local
        }
        return stored
    }

    /// Names of keys without a character. Keyed by "key." so "Home" the key and "Home" the row,
    /// or "Pause" the key and "Pause" the verb, are translated separately.
    static func localizedName(_ english: String) -> String? {
        switch english {
        case "Return": return String(localized: "key.return", defaultValue: "Return", comment: "Key name")
        case "Esc": return String(localized: "key.esc", defaultValue: "Esc", comment: "Key name, Escape")
        case "Delete": return String(localized: "key.delete", defaultValue: "Delete", comment: "Key name, the Mac delete (backspace) key")
        case "Tab": return String(localized: "key.tab", defaultValue: "Tab", comment: "Key name")
        case "Space": return String(localized: "key.space", defaultValue: "Space", comment: "Key name, space bar")
        case "Caps Lock": return String(localized: "key.capslock", defaultValue: "Caps Lock", comment: "Key name")
        case "Home": return String(localized: "key.home", defaultValue: "Home", comment: "Key name, jumps to the start")
        case "End": return String(localized: "key.end", defaultValue: "End", comment: "Key name, jumps to the end")
        case "Page Up": return String(localized: "key.pageup", defaultValue: "Page Up", comment: "Key name")
        case "Page Down": return String(localized: "key.pagedown", defaultValue: "Page Down", comment: "Key name")
        case "Fwd Del": return String(localized: "key.fwddel", defaultValue: "Fwd Del", comment: "Key name, forward delete; keep short")
        case "Enter": return String(localized: "key.enter", defaultValue: "Enter", comment: "Key name, keypad Enter")
        case "Pause": return String(localized: "key.pause", defaultValue: "Pause", comment: "Key name")
        case "Insert": return String(localized: "key.insert", defaultValue: "Insert", comment: "Key name")
        case "Print": return String(localized: "key.print", defaultValue: "Print", comment: "Key name, Print Screen")
        case "Menu": return String(localized: "key.menu", defaultValue: "Menu", comment: "Key name, context menu key")
        case "Mute": return String(localized: "key.mute", defaultValue: "Mute", comment: "Key name")
        case "L Ctrl": return String(localized: "key.lctrl", defaultValue: "L Ctrl", comment: "Key name, left Control; keep short")
        case "R Ctrl": return String(localized: "key.rctrl", defaultValue: "R Ctrl", comment: "Key name, right Control; keep short")
        case "L Shift": return String(localized: "key.lshift", defaultValue: "L Shift", comment: "Key name, left Shift; keep short")
        case "R Shift": return String(localized: "key.rshift", defaultValue: "R Shift", comment: "Key name, right Shift; keep short")
        case "L Option": return String(localized: "key.loption", defaultValue: "L Option", comment: "Key name, left Option; keep short")
        case "R Option": return String(localized: "key.roption", defaultValue: "R Option", comment: "Key name, right Option; keep short")
        case "L Cmd": return String(localized: "key.lcmd", defaultValue: "L Cmd", comment: "Key name, left Command; keep short")
        case "R Cmd": return String(localized: "key.rcmd", defaultValue: "R Cmd", comment: "Key name, right Command; keep short")
        default: return nil
        }
    }

    /// Usages that are real keys (excludes 0x00 none and 0x01-0x03 rollover/POST errors).
    public static func isCountable(_ usage: UInt32) -> Bool {
        (0x04...0xE7).contains(usage)
    }
}
