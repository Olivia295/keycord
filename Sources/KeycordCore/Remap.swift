import Foundation

/// Per-keyboard key remaps, applied with macOS's own `hidutil` (UserKeyMapping, matched by
/// VendorID/ProductID). No kernel extension, no root. macOS forgets the mapping when the
/// keyboard is unplugged, so the app re-applies it whenever the keyboard connects.
public enum RemapPreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case swapCommandOption
    case capsToEscape
    case capsToControl

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .swapCommandOption: return String(localized: "Swap ⌘ and ⌥ (Windows layout)")
        case .capsToEscape: return String(localized: "Caps Lock → Esc")
        case .capsToControl: return String(localized: "Caps Lock → Control")
        }
    }

    /// (source usage, destination usage) on the Keyboard page.
    public var pairs: [(UInt16, UInt16)] {
        switch self {
        case .swapCommandOption: return [(0xE3, 0xE2), (0xE2, 0xE3), (0xE7, 0xE6), (0xE6, 0xE7)]
        case .capsToEscape: return [(0x39, 0x29)]
        case .capsToControl: return [(0x39, 0xE0)]
        }
    }

    /// Presets that remap the same source key cannot both be on.
    public var conflicts: Set<RemapPreset> {
        switch self {
        case .capsToEscape: return [.capsToControl]
        case .capsToControl: return [.capsToEscape]
        case .swapCommandOption: return []
        }
    }
}

public enum Remap {
    /// `HIDKeyboardModifierMappingSrc/Dst` use (usage page << 32) | usage.
    public static func hidutilCode(_ usage: UInt16) -> UInt64 { 0x7_0000_0000 | UInt64(usage) }

    public static func mapping(for presets: Set<RemapPreset>) -> [[String: UInt64]] {
        let ordered = RemapPreset.allCases.filter(presets.contains)
        return ordered.flatMap { $0.pairs }.map {
            ["HIDKeyboardModifierMappingSrc": hidutilCode($0.0), "HIDKeyboardModifierMappingDst": hidutilCode($0.1)]
        }
    }

    public static func matchingJSON(vendorID: Int, productID: Int) -> String {
        "{\"VendorID\":\(vendorID),\"ProductID\":\(productID)}"
    }

    public static func setJSON(_ presets: Set<RemapPreset>) -> String {
        let items = mapping(for: presets).map {
            "{\"HIDKeyboardModifierMappingSrc\":\($0["HIDKeyboardModifierMappingSrc"]!),\"HIDKeyboardModifierMappingDst\":\($0["HIDKeyboardModifierMappingDst"]!)}"
        }
        return "{\"UserKeyMapping\":[\(items.joined(separator: ","))]}"
    }

    @discardableResult
    static func hidutil(_ args: [String]) -> (status: Int32, output: String) {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/hidutil")
        p.arguments = args
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        do { try p.run() } catch { return (-1, "\(error)") }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        return (p.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    /// Apply (or clear, with an empty set) the remap for one keyboard model.
    @discardableResult
    public static func apply(_ presets: Set<RemapPreset>, vendorID: Int, productID: Int) -> Bool {
        hidutil(["property", "--matching", matchingJSON(vendorID: vendorID, productID: productID),
                 "--set", setJSON(presets)]).status == 0
    }

    /// Read back the active mapping as (src, dst) usage pairs, to confirm what macOS really holds.
    public static func current(vendorID: Int, productID: Int) -> [(UInt16, UInt16)] {
        let out = hidutil(["property", "--matching", matchingJSON(vendorID: vendorID, productID: productID),
                           "--get", "UserKeyMapping"]).output
        return parseHidutilGet(out)
    }

    /// `hidutil --get UserKeyMapping` prints a plist-ish dump per service; pull Src/Dst numbers out.
    public static func parseHidutilGet(_ text: String) -> [(UInt16, UInt16)] {
        var srcs: [UInt64] = [], dsts: [UInt64] = []
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ";"))) }
            guard parts.count == 2, let v = UInt64(parts[1]) else { continue }
            if parts[0].contains("HIDKeyboardModifierMappingSrc") { srcs.append(v) }
            if parts[0].contains("HIDKeyboardModifierMappingDst") { dsts.append(v) }
        }
        var seen = Set<String>()
        var result: [(UInt16, UInt16)] = []
        for (s, d) in zip(srcs, dsts) {
            let pair = (UInt16(truncatingIfNeeded: s & 0xFFFF), UInt16(truncatingIfNeeded: d & 0xFFFF))
            // A keyboard with several interfaces lists the same mapping once per service.
            if seen.insert("\(pair.0)>\(pair.1)").inserted { result.append(pair) }
        }
        return result
    }
}

/// Automatic Wooting profile per frontmost app.
public struct ProfileRule: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var bundleID: String
    public var appName: String
    public var profile: Int
    public var id: String { bundleID }
    public init(bundleID: String, appName: String, profile: Int) {
        self.bundleID = bundleID; self.appName = appName; self.profile = profile
    }
}

public struct ProfileRules: Codable, Equatable, Sendable {
    public var rules: [ProfileRule] = []
    /// Profile to return to when an app without a rule comes to the front (nil = leave as is).
    public var fallback: Int?
    public init(rules: [ProfileRule] = [], fallback: Int? = nil) { self.rules = rules; self.fallback = fallback }

    public func target(for bundleID: String?) -> Int? {
        if let bundleID, let r = rules.first(where: { $0.bundleID == bundleID }) { return r.profile }
        return fallback
    }
}
