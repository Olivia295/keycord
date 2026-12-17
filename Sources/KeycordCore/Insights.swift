import Foundation

/// Everything the stats window shows, derived from one keyboard's `DeviceStats`.
public struct Insights: Sendable {
    public var total: Int
    public var today: Int
    public var currentStreak: Int
    public var longestStreak: Int
    public var bestDay: (day: String, count: Int)?
    public var activeMinutesToday: Int
    public var activeMinutesTotal: Int
    /// Presses per active minute, overall.
    public var pace: Double?
    /// Hour of day (0-23) with the most presses.
    public var peakHour: Int?
    /// Weekday (0 = Sunday) with the most presses.
    public var peakWeekday: Int?
    /// Backspace + forward delete as a share of all presses.
    public var correctionRate: Double
    public var load: Ergonomics.Load
    public var topShortcuts: [(label: String, count: Int)]
    public var topApps: [(name: String, count: Int)]
    /// Median burst speed (bucket midpoint) and best burst ever.
    public var typicalWPM: Int?
    public var bestWPM: Int?
    public var bursts: Int
    public var profileShares: [(profile: Int, count: Int)]
    public var depthPresses: Int
    /// Average press depth, 0...1 of full travel.
    public var averageDepth: Double?
    /// Share of analog presses that went past 95% of travel.
    public var bottomOutRate: Double?

    public init(_ s: DeviceStats, now: Date = Date(), calendar: Calendar = .current) {
        total = s.total
        today = s.today(now, calendar: calendar)
        (currentStreak, longestStreak) = Self.streaks(s.daily, now: now, calendar: calendar)
        bestDay = s.daily.filter { $0.value > 0 }.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }
            .map { ($0.key, $0.value) }
        activeMinutesToday = s.activeMinutes[KeyStats.dayKey(now, calendar: calendar)] ?? 0
        activeMinutesTotal = s.activeMinutes.values.reduce(0, +)
        pace = activeMinutesTotal > 0 ? Double(s.daily.filter { s.activeMinutes[$0.key] != nil }.values.reduce(0, +)) / Double(activeMinutesTotal) : nil

        let byHour = (0..<24).map { h in (0..<7).reduce(0) { $0 + s.punchCard[$1 * 24 + h] } }
        let byDay = (0..<7).map { d in s.punchCard[(d * 24)..<(d * 24 + 24)].reduce(0, +) }
        peakHour = byHour.max().flatMap { $0 > 0 ? byHour.firstIndex(of: $0) : nil }
        peakWeekday = byDay.max().flatMap { $0 > 0 ? byDay.firstIndex(of: $0) : nil }

        correctionRate = s.total > 0 ? Double((s.perKey[0x2A] ?? 0) + (s.perKey[0x4C] ?? 0)) / Double(s.total) : 0
        load = Ergonomics.load(perKey: s.perKey)
        topShortcuts = s.shortcuts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(8).map { ($0.key, $0.value) }
        topApps = s.apps.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .prefix(6).map { (s.appNames[$0.key] ?? $0.key, $0.value) }

        bursts = s.wpmBuckets.reduce(0, +)
        typicalWPM = Self.medianBucket(s.wpmBuckets).map { $0 * 10 + 5 }
        bestWPM = s.bestWPM.values.max()
        profileShares = s.profiles.compactMap { k, v in Int(k).map { ($0, v) } }.sorted { $0.profile < $1.profile }

        depthPresses = s.depthBuckets.reduce(0, +)
        if depthPresses > 0 {
            let sum = s.depthBuckets.enumerated().reduce(0.0) { $0 + (Double($1.offset) + 0.5) * 0.05 * Double($1.element) }
            averageDepth = sum / Double(depthPresses)
            bottomOutRate = Double(s.depthBuckets[19]) / Double(depthPresses)
        }
    }

    /// Current streak counts today, or yesterday if today has no presses yet.
    static func streaks(_ daily: [String: Int], now: Date, calendar: Calendar) -> (current: Int, longest: Int) {
        let active = Set(daily.filter { $0.value > 0 }.keys)
        guard !active.isEmpty else { return (0, 0) }
        func key(_ back: Int) -> String {
            KeyStats.dayKey(calendarDay: calendar.date(byAdding: .day, value: -back, to: KeyStats.calendarDay(now, calendar: calendar))!,
                            calendar: calendar)
        }
        var start = active.contains(key(0)) ? 0 : 1
        var current = 0
        while active.contains(key(start)) { current += 1; start += 1 }

        let days = active.compactMap { k -> Date? in
            let p = k.split(separator: "-").compactMap { Int($0) }
            guard p.count == 3 else { return nil }
            return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))
        }.sorted()
        var longest = 1, run = 1
        for (a, b) in zip(days, days.dropFirst()) {
            let gap = calendar.dateComponents([.day], from: a, to: b).day ?? 0
            run = gap == 1 ? run + 1 : 1
            longest = max(longest, run)
        }
        return (current, max(longest, current))
    }

    static func medianBucket(_ buckets: [Int]) -> Int? {
        let n = buckets.reduce(0, +)
        guard n > 0 else { return nil }
        var seen = 0
        for (i, c) in buckets.enumerated() {
            seen += c
            if seen * 2 >= n { return i }
        }
        return nil
    }

    /// A playful comparison for finger travel; nil while the distance is too short to compare.
    public static func travelComparison(meters: Double, locale: Locale = .current) -> String? {
        func x(_ n: Double) -> String { n.formatted(.number.precision(.fractionLength(1)).locale(locale)) }
        if meters >= 400 { return String(localized: "\(x(meters / 400)) laps of a 400 m track") }
        if meters >= 100 { return String(localized: "\(x(meters / 105)) football pitches") }
        if meters >= 23.77 { return String(localized: "\(x(meters / 23.77)) tennis courts") }
        return nil
    }
}
