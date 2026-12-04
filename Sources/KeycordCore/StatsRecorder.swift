import Foundation

/// One key transition, with the context needed for richer stats.
public struct KeyEvent: Sendable {
    public var device: String
    public var usage: UInt16
    public var down: Bool
    /// Monotonic seconds (e.g. `ProcessInfo.systemUptime`), used for burst timing only.
    public var time: TimeInterval
    public var date: Date
    public var appBundleID: String?
    public var appName: String?
    public var profile: Int?
    /// False in apps the user excluded from details: the press counts, its shortcut does not.
    public var recordsShortcuts: Bool

    public init(device: String, usage: UInt16, down: Bool, time: TimeInterval, date: Date = Date(),
                appBundleID: String? = nil, appName: String? = nil, profile: Int? = nil, recordsShortcuts: Bool = true) {
        self.device = device; self.usage = usage; self.down = down; self.time = time; self.date = date
        self.appBundleID = appBundleID; self.appName = appName; self.profile = profile
        self.recordsShortcuts = recordsShortcuts
    }
}

/// Turns key events into aggregate stats. Holds a little transient state in memory
/// (modifiers held, current typing burst) that is never written to disk.
public struct StatsRecorder: Sendable {
    /// A pause longer than this ends a typing burst.
    public static let burstGap: TimeInterval = 2.0
    /// Bursts shorter than this are too noisy to rate.
    public static let minBurstChars = 25
    public static let minBurstSeconds: TimeInterval = 5

    struct Burst: Sendable { var start: TimeInterval; var last: TimeInterval; var chars: Int; var date: Date }

    private var held: [String: Set<UInt16>] = [:]
    private var lastMinute: [String: Int] = [:]
    private var bursts: [String: Burst] = [:]

    public init() {}

    public static func isModifier(_ u: UInt16) -> Bool { (0xE0...0xE7).contains(u) }

    /// Keys that produce a character, for typing speed: letters, digits, space, punctuation.
    public static func isCharacter(_ u: UInt16) -> Bool {
        (0x04...0x27).contains(u) || u == 0x2C || (0x2D...0x38).contains(u) || u == 0x64
    }

    public mutating func handle(_ e: KeyEvent, into stats: inout KeyStats, calendar: Calendar = .current) {
        if Self.isModifier(e.usage) {
            if e.down { held[e.device, default: []].insert(e.usage) } else { held[e.device]?.remove(e.usage) }
        }
        guard e.down else { return }

        flush(device: e.device, now: e.time, into: &stats, calendar: calendar)
        stats.record(device: e.device, usage: e.usage, at: e.date, calendar: calendar)

        let shortcut = Self.isModifier(e.usage) ? nil : Self.shortcutLabel(held: held[e.device] ?? [], usage: e.usage)
        let minute = Int(e.date.timeIntervalSince1970 / 60)
        let newMinute = lastMinute[e.device] != minute
        lastMinute[e.device] = minute
        let day = KeyStats.dayKey(e.date, calendar: calendar)

        stats.update(e.device) { s in
            if let shortcut, e.recordsShortcuts { s.shortcuts[shortcut, default: 0] += 1 }
            if newMinute { s.activeMinutes[day, default: 0] += 1 }
            if let b = e.appBundleID {
                s.apps[b, default: 0] += 1
                if let n = e.appName { s.appNames[b] = n }
            }
            if let p = e.profile { s.profiles[String(p), default: 0] += 1 }
        }

        // Typing bursts: only plain characters count (a shortcut is not typing).
        if Self.isCharacter(e.usage) && shortcut == nil {
            if var b = bursts[e.device] {
                b.last = e.time; b.chars += 1; b.date = e.date
                bursts[e.device] = b
            } else {
                bursts[e.device] = Burst(start: e.time, last: e.time, chars: 1, date: e.date)
            }
        }
    }

    /// Close bursts that have been idle longer than `burstGap`. Call on every event and from a timer.
    public mutating func flush(device: String? = nil, now: TimeInterval, into stats: inout KeyStats, calendar: Calendar = .current) {
        for (dev, b) in bursts where device == nil || dev == device {
            guard now - b.last > Self.burstGap else { continue }
            bursts[dev] = nil
            guard let wpm = Self.wpm(chars: b.chars, seconds: b.last - b.start) else { continue }
            let day = KeyStats.dayKey(b.date, calendar: calendar)
            stats.update(dev) { s in
                s.wpmBuckets[min(wpm / 10, s.wpmBuckets.count - 1)] += 1
                s.bestWPM[day] = max(s.bestWPM[day] ?? 0, wpm)
            }
        }
    }

    /// Standard WPM: five characters count as one word.
    public static func wpm(chars: Int, seconds: TimeInterval) -> Int? {
        guard chars >= minBurstChars, seconds >= minBurstSeconds else { return nil }
        return min(Int((Double(chars) / 5) / (seconds / 60)), 250)
    }

    /// "⇧⌘Z" style label, in Apple's modifier order (⌃⌥⇧⌘). Nil unless ⌘, ⌃ or ⌥ is held.
    public static func shortcutLabel(held: Set<UInt16>, usage: UInt16) -> String? {
        let ctrl = held.contains(0xE0) || held.contains(0xE4)
        let opt = held.contains(0xE2) || held.contains(0xE6)
        let shift = held.contains(0xE1) || held.contains(0xE5)
        let cmd = held.contains(0xE3) || held.contains(0xE7)
        guard ctrl || opt || cmd else { return nil }
        var s = ""
        if ctrl { s += "⌃" }
        if opt { s += "⌥" }
        if shift { s += "⇧" }
        if cmd { s += "⌘" }
        let key = KeyNames.label(usage)
        return s + (key == "Space" ? "Space" : key)
    }
}
