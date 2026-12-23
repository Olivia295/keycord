import Foundation

/// Physical model of an ANSI keyboard: where each key sits and which finger presses it
/// under standard touch typing. Used for the heatmap and the hand/finger/distance stats.
public enum KeyboardLayout {
    /// One key unit (1u) is 19.05 mm, the standard key pitch.
    public static let unitMM = 19.05

    public struct Key: Sendable {
        public let usage: UInt16
        public let width: Double
        public let label: String
        /// Centre, in key units from the top-left of the main block.
        public let x: Double
        public let y: Double
    }

    public enum Row: Int, CaseIterable, Sendable {
        case function, number, top, home, bottom, thumb
        public var title: String {
            switch self {
            case .function: return String(localized: "Function row")
            case .number: return String(localized: "Number row")
            case .top: return String(localized: "Top row")
            case .home: return String(localized: "Home row")
            case .bottom: return String(localized: "Bottom row")
            case .thumb: return String(localized: "Thumb row")
            }
        }
    }

    static func keys(_ s: String) -> [(UInt16, Double, String)] {
        s.map { c in
            let u: UInt16
            switch c {
            case "a"..."z": u = 0x04 + UInt16(c.asciiValue! - 97)
            case "1"..."9": u = 0x1E + UInt16(c.asciiValue! - 49)
            case "0": u = 0x27
            case "-": u = 0x2D
            case "=": u = 0x2E
            case "[": u = 0x2F
            case "]": u = 0x30
            case "\\": u = 0x31
            case ";": u = 0x33
            case "'": u = 0x34
            case "`": u = 0x35
            case ",": u = 0x36
            case ".": u = 0x37
            case "/": u = 0x38
            default: u = 0
            }
            return (u, 1, String(c).uppercased())
        }
    }

    /// ANSI 75%: rows of (usage, width in u, label).
    public static let rowSpecs: [[(UInt16, Double, String)]] = [
        [(0x29, 1, "esc")] + (0x3A...0x45).map { (UInt16($0), 1, "F\($0 - 0x39)") },
        keys("`1234567890-=") + [(0x2A, 2, "⌫")],
        [(0x2B, 1.5, "⇥")] + keys("qwertyuiop[]") + [(0x31, 1.5, "\\")],
        [(0x39, 1.75, "⇪")] + keys("asdfghjkl;'") + [(0x28, 2.25, "⏎")],
        [(0xE1, 2.25, "⇧")] + keys("zxcvbnm,./") + [(0xE5, 1.75, "⇧"), (0x52, 1, "↑")],
        [(0xE0, 1.25, "⌃"), (0xE2, 1.25, "⌥"), (0xE3, 1.25, "⌘"), (0x2C, 6, ""),
         (0xE7, 1.25, "⌘"), (0xE6, 1, "⌥"), (0x50, 1, "←"), (0x51, 1, "↓"), (0x4F, 1, "→")],
    ]

    public static let rows: [[Key]] = rowSpecs.enumerated().map { y, row in
        var x = 0.0
        return row.map { u, w, label in
            defer { x += w }
            return Key(usage: u, width: w, label: label, x: x + w / 2, y: Double(y) + 0.5)
        }
    }

    /// The heatmap's rows for a physical layout. The hand and finger statistics always use ANSI
    /// (`rows`): fingers reach the same keys on all three.
    public static func rows(for layout: PhysicalLayout, appleISO: Bool = false) -> [[Key]] {
        place(layout.rowSpecs(appleISO: appleISO))
    }

    static func place(_ specs: [[(UInt16, Double, String)]]) -> [[Key]] {
        specs.enumerated().map { y, row in
            var x = 0.0
            return row.map { u, w, label in
                defer { x += w }
                return Key(usage: u, width: w, label: label, x: x + w / 2, y: Double(y) + 0.5)
            }
        }
    }

    public static let byUsage: [UInt16: (key: Key, row: Row)] = {
        var m: [UInt16: (Key, Row)] = [:]
        for (i, r) in rows.enumerated() { for k in r { m[k.usage] = (k, Row(rawValue: i)!) } }
        return m
    }()
}

/// The three key shapes keyboards come in: ANSI (US), ISO (most of Europe: a tall Return and a
/// key left of Z) and JIS (Japan: ¥, ろ, 英数 and かな).
public enum PhysicalLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case ansi, iso, jis
    public var id: Self { self }

    func rowSpecs(appleISO: Bool) -> [[(UInt16, Double, String)]] {
        let k = KeyboardLayout.keys
        let ansi = KeyboardLayout.rowSpecs
        switch self {
        case .ansi:
            return ansi
        case .iso:
            // Apple's ISO keyboards send 0x64 from the key left of 1 and 0x35 from the one left of Z.
            let (topLeft, besideZ): (UInt16, UInt16) = appleISO ? (0x64, 0x35) : (0x35, 0x64)
            return [
                ansi[0],
                [(topLeft, 1, "`")] + k("1234567890-=") + [(0x2A, 2, "⌫")],
                [(0x2B, 1.5, "⇥")] + k("qwertyuiop[]") + [(0x28, 1.5, "⏎")],
                [(0x39, 1.75, "⇪")] + k("asdfghjkl;'") + [(0x32, 1, "#"), (0x28, 1.25, "")],
                [(0xE1, 1.25, "⇧"), (besideZ, 1, "<")] + k("zxcvbnm,./") + [(0xE5, 1.75, "⇧"), (0x52, 1, "↑")],
                ansi[5],
            ]
        case .jis:
            return [
                ansi[0],
                k("1234567890-") + [(0x2E, 1, "^"), (0x89, 1, "¥"), (0x2A, 2, "⌫")],
                [(0x2B, 1.5, "⇥")] + k("qwertyuiop") + [(0x2F, 1, "@"), (0x30, 1, "["), (0x28, 1.5, "⏎")],
                [(0xE0, 1.75, "⌃")] + k("asdfghjkl;") + [(0x34, 1, ":"), (0x32, 1, "]"), (0x28, 1.25, "")],
                [(0xE1, 2, "⇧")] + k("zxcvbnm,./") + [(0x87, 1, "_"), (0xE5, 1, "⇧"), (0x52, 1, "↑")],
                [(0x39, 1, "⇪"), (0xE2, 1, "⌥"), (0xE3, 1.25, "⌘"), (0x91, 1.25, "英数"), (0x2C, 5, ""),
                 (0x90, 1.25, "かな"), (0xE7, 1.25, "⌘"), (0x50, 1, "←"), (0x51, 1, "↓"), (0x4F, 1, "→")],
            ]
        }
    }

    /// The layout a keyboard's own presses give away: JIS-only keys, then ISO-only keys, else
    /// `fallback` (the Mac's keyboard type for its built-in keyboard, ANSI otherwise).
    public static func guess(perKey: [UInt16: Int], fallback: PhysicalLayout = .ansi) -> PhysicalLayout {
        func pressed(_ u: [UInt16]) -> Bool { u.contains { (perKey[$0] ?? 0) > 0 } }
        if pressed([0x87, 0x88, 0x89, 0x8A, 0x8B, 0x90, 0x91]) { return .jis }
        if pressed([0x64, 0x32]) { return .iso }
        return fallback
    }
}

public enum Hand: String, Sendable { case left, right }

public enum Finger: Int, CaseIterable, Sendable {
    case leftPinky, leftRing, leftMiddle, leftIndex, leftThumb, rightThumb, rightIndex, rightMiddle, rightRing, rightPinky

    public var hand: Hand { rawValue <= 4 ? .left : .right }
    public var isThumb: Bool { self == .leftThumb || self == .rightThumb }

    public var shortName: String {
        switch self {
        case .leftPinky: return String(localized: "L pinky", comment: "Chart label: left little finger; keep short")
        case .leftRing: return String(localized: "L ring", comment: "Chart label: left ring finger; keep short")
        case .leftMiddle: return String(localized: "L middle", comment: "Chart label: left middle finger; keep short")
        case .leftIndex: return String(localized: "L index", comment: "Chart label: left index finger; keep short")
        case .leftThumb: return String(localized: "L thumb", comment: "Chart label: left thumb; keep short")
        case .rightThumb: return String(localized: "R thumb", comment: "Chart label: right thumb; keep short")
        case .rightIndex: return String(localized: "R index", comment: "Chart label: right index finger; keep short")
        case .rightMiddle: return String(localized: "R middle", comment: "Chart label: right middle finger; keep short")
        case .rightRing: return String(localized: "R ring", comment: "Chart label: right ring finger; keep short")
        case .rightPinky: return String(localized: "R pinky", comment: "Chart label: right little finger; keep short")
        }
    }

    /// The key this finger rests on (thumbs rest on the space bar, a little in from each end).
    var home: (x: Double, y: Double) {
        let space = KeyboardLayout.byUsage[0x2C]!.key
        switch self {
        case .leftPinky: return Self.center(0x04)
        case .leftRing: return Self.center(0x16)
        case .leftMiddle: return Self.center(0x07)
        case .leftIndex: return Self.center(0x09)
        case .rightIndex: return Self.center(0x0D)
        case .rightMiddle: return Self.center(0x0E)
        case .rightRing: return Self.center(0x0F)
        case .rightPinky: return Self.center(0x33)
        case .leftThumb: return (space.x - space.width / 2 + 0.75, space.y)
        case .rightThumb: return (space.x + space.width / 2 - 0.75, space.y)
        }
    }

    static func center(_ u: UInt16) -> (x: Double, y: Double) {
        let k = KeyboardLayout.byUsage[u]!.key
        return (k.x, k.y)
    }
}

public enum Ergonomics {
    /// The finger the standard touch-typing chart gives a key: an assumption, not something Keycord
    /// can observe. Nil for keys outside the model (numpad, nav cluster).
    public static func finger(for u: UInt16) -> Finger? {
        if let f = fingerMap[u] { return f }
        return nil
    }

    static let fingerMap: [UInt16: Finger] = {
        var m: [UInt16: Finger] = [:]
        func set(_ f: Finger, _ s: String) { for (u, _, _) in KeyboardLayout.keys(s) { m[u] = f } }
        set(.leftPinky, "`1qaz"); set(.leftRing, "2wsx"); set(.leftMiddle, "3edc"); set(.leftIndex, "45rtfgvb")
        set(.rightIndex, "67yuhjnm"); set(.rightMiddle, "8ik,"); set(.rightRing, "9ol."); set(.rightPinky, "0-=p[]\\;'/")
        for u: UInt16 in [0x29, 0x2B, 0x39, 0xE1, 0xE0, 0xE2] { m[u] = .leftPinky }
        for u: UInt16 in [0x2A, 0x28, 0xE5, 0xE6] { m[u] = .rightPinky }
        m[0xE3] = .leftThumb; m[0xE7] = .rightThumb
        m[0x50] = .rightIndex; m[0x51] = .rightMiddle; m[0x52] = .rightMiddle; m[0x4F] = .rightRing
        let fRow: [Finger] = [.leftRing, .leftMiddle, .leftIndex, .leftIndex, .leftIndex, .rightIndex,
                              .rightIndex, .rightMiddle, .rightRing, .rightPinky, .rightPinky, .rightPinky]
        for (i, f) in fRow.enumerated() { m[UInt16(0x3A + i)] = f }
        return m
    }()

    /// Millimetres a finger travels for one press: from its home key to the key and back.
    public static func travelMM(for u: UInt16) -> Double {
        guard u != 0x2C, let f = finger(for: u), let k = KeyboardLayout.byUsage[u]?.key else { return 0 }
        let h = f.home
        let d = ((k.x - h.x) * (k.x - h.x) + (k.y - h.y) * (k.y - h.y)).squareRoot()
        return 2 * d * KeyboardLayout.unitMM
    }

    public struct Load: Sendable, Equatable {
        /// Presses per finger. The space bar is split evenly between the thumbs.
        public var fingers: [Finger: Double] = [:]
        public var rows: [KeyboardLayout.Row: Int] = [:]
        public var travelMeters: Double = 0
        /// Presses on keys outside the model (numpad, navigation cluster).
        public var unmapped: Int = 0

        public var left: Double { fingers.filter { $0.key.hand == .left && !$0.key.isThumb }.values.reduce(0, +) }
        public var right: Double { fingers.filter { $0.key.hand == .right && !$0.key.isThumb }.values.reduce(0, +) }
        /// Left share of non-thumb presses, 0...1.
        public var leftShare: Double { left + right > 0 ? left / (left + right) : 0.5 }
        /// Home row share of all presses on the modelled rows (same base as the per-row figures).
        public var homeRowShare: Double {
            let total = rows.values.reduce(0, +)
            return total > 0 ? Double(rows[.home] ?? 0) / Double(total) : 0
        }
    }

    public static func load(perKey: [UInt16: Int]) -> Load {
        var l = Load()
        var mm = 0.0
        for (u, n) in perKey {
            if u == 0x2C {
                l.fingers[.leftThumb, default: 0] += Double(n) / 2
                l.fingers[.rightThumb, default: 0] += Double(n) / 2
            } else if let f = finger(for: u) {
                l.fingers[f, default: 0] += Double(n)
            } else {
                l.unmapped += n
            }
            if let row = KeyboardLayout.byUsage[u]?.row { l.rows[row, default: 0] += n }
            mm += travelMM(for: u) * Double(n)
        }
        l.travelMeters = mm / 1000
        return l
    }
}
