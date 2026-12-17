import Foundation

/// Per-device statistics. Everything here is an aggregate count — never key order,
/// timestamps of individual presses, or text — so the data cannot be turned back into
/// what was typed. `testEncodedStatsHoldOnlyAggregates` enforces that on the encoded JSON.
public struct DeviceStats: Codable, Equatable, Sendable {
    public var total: Int = 0
    /// HID usage (page 0x07) -> presses
    public var perKey: [UInt16: Int] = [:]
    /// "yyyy-MM-dd" -> presses that day
    public var daily: [String: Int] = [:]
    public var firstSeen: Date?

    // v2 — all optional in the file so v1 data loads unchanged.
    /// 7 x 24 punch card: index = weekday(0 = Sunday) * 24 + hour.
    public var punchCard: [Int] = Array(repeating: 0, count: 168)
    /// "yyyy-MM-dd" -> minutes in which at least one key was pressed.
    public var activeMinutes: [String: Int] = [:]
    /// Shortcut label ("⌘C", "⇧⌘Z") -> presses. Only chords with ⌘, ⌃ or ⌥.
    public var shortcuts: [String: Int] = [:]
    /// Bundle ID -> presses while that app was in front.
    public var apps: [String: Int] = [:]
    /// Bundle ID -> display name, for showing `apps`.
    public var appNames: [String: String] = [:]
    /// Wooting profile index (as string) -> presses.
    public var profiles: [String: Int] = [:]
    /// Typing bursts' speed: histogram of words per minute in 10-WPM buckets (index = wpm / 10).
    public var wpmBuckets: [Int] = Array(repeating: 0, count: 20)
    /// "yyyy-MM-dd" -> fastest burst that day, in WPM.
    public var bestWPM: [String: Int] = [:]
    /// Analog keyboards: histogram of how far each press went, in 5% steps of full travel (index 0...19).
    public var depthBuckets: [Int] = Array(repeating: 0, count: 20)
    /// Clicks, scrolling and cursor travel, for devices with a mouse or trackpad.
    public var pointer: PointerStats?

    public init() {}

    /// Any key press or pointer activity recorded.
    public var hasActivity: Bool { total > 0 || !(pointer?.isEmpty ?? true) }

    enum CodingKeys: String, CodingKey {
        case total, perKey, daily, firstSeen, punchCard, activeMinutes, shortcuts, apps, appNames, profiles,
             wpmBuckets, bestWPM, depthBuckets, pointer
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        total = try c.decodeIfPresent(Int.self, forKey: .total) ?? 0
        perKey = try c.decodeIfPresent([UInt16: Int].self, forKey: .perKey) ?? [:]
        daily = try c.decodeIfPresent([String: Int].self, forKey: .daily) ?? [:]
        firstSeen = try c.decodeIfPresent(Date.self, forKey: .firstSeen)
        punchCard = Self.fixed(try c.decodeIfPresent([Int].self, forKey: .punchCard), 168)
        activeMinutes = try c.decodeIfPresent([String: Int].self, forKey: .activeMinutes) ?? [:]
        shortcuts = try c.decodeIfPresent([String: Int].self, forKey: .shortcuts) ?? [:]
        apps = try c.decodeIfPresent([String: Int].self, forKey: .apps) ?? [:]
        appNames = try c.decodeIfPresent([String: String].self, forKey: .appNames) ?? [:]
        profiles = try c.decodeIfPresent([String: Int].self, forKey: .profiles) ?? [:]
        wpmBuckets = Self.fixed(try c.decodeIfPresent([Int].self, forKey: .wpmBuckets), 20)
        bestWPM = try c.decodeIfPresent([String: Int].self, forKey: .bestWPM) ?? [:]
        depthBuckets = Self.fixed(try c.decodeIfPresent([Int].self, forKey: .depthBuckets), 20)
        pointer = try c.decodeIfPresent(PointerStats.self, forKey: .pointer)
    }

    static func fixed(_ a: [Int]?, _ n: Int) -> [Int] {
        guard let a, a.count == n else { return Array(repeating: 0, count: n) }
        return a
    }

    public func today(_ now: Date = Date(), calendar: Calendar = .current) -> Int {
        daily[KeyStats.dayKey(now, calendar: calendar)] ?? 0
    }

    public func topKeys(_ n: Int) -> [(usage: UInt16, count: Int)] {
        perKey.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(n).map { ($0.key, $0.value) }
    }

    /// Last `days` days, oldest first, zero-filled.
    public func history(days: Int, now: Date = Date(), calendar: Calendar = .current) -> [(day: Date, count: Int)] {
        let start = KeyStats.calendarDay(now, calendar: calendar)
        return (0..<days).reversed().compactMap { back in
            guard let d = calendar.date(byAdding: .day, value: -back, to: start) else { return nil }
            return (d, daily[KeyStats.dayKey(calendarDay: d, calendar: calendar)] ?? 0)
        }
    }
}

public struct KeyStats: Codable, Equatable, Sendable {
    public var devices: [String: DeviceStats] = [:]
    public init() {}

    /// Basic count: total, per key, per day and the punch card.
    public mutating func record(device: String, usage: UInt16, at date: Date = Date(), calendar: Calendar = .current) {
        update(device) { s in
            if s.firstSeen == nil { s.firstSeen = date }
            s.total += 1
            s.perKey[usage, default: 0] += 1
            s.daily[Self.dayKey(date, calendar: calendar), default: 0] += 1
            let c = calendar.dateComponents([.weekday, .hour], from: date)
            if let wd = c.weekday, let h = c.hour { s.punchCard[(wd - 1) * 24 + h] += 1 }
        }
    }

    public mutating func update(_ device: String, _ body: (inout DeviceStats) -> Void) {
        var s = devices[device] ?? DeviceStats()
        body(&s)
        devices[device] = s
    }

    /// Moves clicks, scrolling, cursor travel and gestures from one device to another that has
    /// none yet: a laptop's trackpad, counted with its keyboard before they were listed apart.
    /// Returns whether anything moved.
    @discardableResult
    public mutating func movePointerStats(from source: String, to destination: String) -> Bool {
        guard let pointer = devices[source]?.pointer, !pointer.isEmpty,
              devices[destination]?.pointer?.isEmpty ?? true else { return false }
        let from = devices[source]!
        update(destination) { d in
            d.pointer = pointer
            d.firstSeen = d.firstSeen.map { min($0, from.firstSeen ?? $0) } ?? from.firstSeen
            d.appNames.merge(from.appNames.filter { pointer.apps[$0.key] != nil }) { mine, _ in mine }
        }
        devices[source]?.pointer = nil
        return true
    }

    public mutating func reset(device: String? = nil) {
        if let device { devices[device] = nil } else { devices = [:] }
    }

    /// The hour a day starts, 0–6. Presses before it count toward the day before, for people who
    /// work past midnight. Settings sets it at launch.
    nonisolated(unsafe) public static var dayStartHour = 0

    /// The day a moment counts toward, as "yyyy-MM-dd".
    public static func dayKey(_ date: Date, calendar: Calendar = .current) -> String {
        dayKey(calendarDay: calendarDay(date, calendar: calendar), calendar: calendar)
    }

    /// A calendar date as "yyyy-MM-dd", whatever the time of day: for walking through days.
    public static func dayKey(calendarDay date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Midnight of the calendar day a moment counts toward. Before the start hour that is the day
    /// before. Wall-clock hours, so daylight-saving nights need no special case.
    public static func calendarDay(_ date: Date = Date(), calendar: Calendar = .current) -> Date {
        let midnight = calendar.startOfDay(for: date)
        guard dayStartHour > 0, calendar.component(.hour, from: date) < dayStartHour else { return midnight }
        return calendar.date(byAdding: .day, value: -1, to: midnight) ?? midnight
    }
}

/// Suppresses the same key arriving from two interfaces of one keyboard
/// (boot + NKRO interfaces both reporting), which would otherwise double count.
public struct DuplicateFilter: Sendable {
    public var window: TimeInterval
    private var last: [String: (usage: UInt16, iface: UInt64, time: TimeInterval)] = [:]

    public init(window: TimeInterval = 0.008) { self.window = window }

    public mutating func accept(device: String, usage: UInt16, interface: UInt64, time: TimeInterval) -> Bool {
        if let l = last[device], l.usage == usage, l.iface != interface, time - l.time < window {
            return false
        }
        last[device] = (usage, interface, time)
        return true
    }
}

/// JSON persistence in ~/Library/Application Support/Keycord.
public enum Storage {
    public static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("Keycord", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static func load<T: Decodable>(_ type: T.Type, from name: String) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    public static func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: directory.appendingPathComponent(name), options: .atomic)
    }
}
