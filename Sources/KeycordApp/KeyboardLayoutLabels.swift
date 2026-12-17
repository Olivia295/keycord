import Carbon
import KeycordCore

/// Labels for character keys from the keyboard layout in use, so a French AZERTY or German
/// QWERTZ keyboard shows its own letters in the heatmap and in shortcut names.
/// Input methods and non-Latin layouts (Pinyin, Kotoeri, Russian) use the Latin layout under them.
enum KeyboardLayoutLabels {
    /// HID usage -> macOS virtual key code, for keys whose character depends on the layout.
    static let keyCodes: [UInt16: UInt16] = [
        0x04: 0x00, 0x05: 0x0B, 0x06: 0x08, 0x07: 0x02, 0x08: 0x0E, 0x09: 0x03, 0x0A: 0x05, 0x0B: 0x04,
        0x0C: 0x22, 0x0D: 0x26, 0x0E: 0x28, 0x0F: 0x25, 0x10: 0x2E, 0x11: 0x2D, 0x12: 0x1F, 0x13: 0x23,
        0x14: 0x0C, 0x15: 0x0F, 0x16: 0x01, 0x17: 0x11, 0x18: 0x20, 0x19: 0x09, 0x1A: 0x0D, 0x1B: 0x07,
        0x1C: 0x10, 0x1D: 0x06,
        0x1E: 0x12, 0x1F: 0x13, 0x20: 0x14, 0x21: 0x15, 0x22: 0x17, 0x23: 0x16, 0x24: 0x1A, 0x25: 0x1C,
        0x26: 0x19, 0x27: 0x1D,
        0x2D: 0x1B, 0x2E: 0x18, 0x2F: 0x21, 0x30: 0x1E, 0x31: 0x2A, 0x32: 0x2A, 0x33: 0x29, 0x34: 0x27,
        0x35: 0x32, 0x36: 0x2B, 0x37: 0x2F, 0x38: 0x2C, 0x64: 0x0A,
        // JIS: ろ (_) and ¥.
        0x87: 0x5E, 0x89: 0x5D,
    ]

    /// Labels for the current layout; empty if it cannot be read.
    static func current() -> [UInt16: String] {
        // The ASCII-capable layout: the current one when it is (AZERTY, QWERTZ, Dvorak), else the
        // Latin layout under an input method. macOS matches shortcuts against this layout too, so
        // ⌘C pressed with a Russian or Pinyin input source is recorded as ⌘C.
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return [:] }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        let kbdType = UInt32(LMGetKbdType())
        return data.withUnsafeBytes { buf -> [UInt16: String] in
            guard let layout = buf.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else { return [:] }
            var out: [UInt16: String] = [:]
            for (usage, code) in keyCodes {
                var dead: UInt32 = 0
                var chars = [UniChar](repeating: 0, count: 4)
                var length = 0
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDisplay), 0, kbdType,
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &dead, chars.count, &length, &chars)
                guard status == noErr, length > 0 else { continue }
                let c = String(utf16CodeUnits: chars, count: length).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !c.isEmpty, c.unicodeScalars.allSatisfy({ $0.value >= 0x20 }) else { continue }
                // "a" -> "A", but keep "ß" rather than "SS".
                let upper = c.uppercased()
                out[usage] = upper.count == c.count ? upper : c
            }
            return out
        }
    }

    /// Keeps `KeyNames.layoutLabels` in step with the input source the user picks.
    static func startTracking() -> NSObjectProtocol {
        KeyNames.layoutLabels = current()
        return DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil, queue: .main
        ) { _ in
            MainActor.assumeIsolated { KeyNames.layoutLabels = current() }
        }
    }
}
