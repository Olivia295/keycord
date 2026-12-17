import Foundation

/// Which units distances are shown in. `system` follows the Mac's region.
public enum UnitSystem: String, Codable, CaseIterable, Sendable {
    case system, metric, imperial
}

/// Locale-aware text for numbers Keycord shows in sentences and tiles.
public enum Format {
    /// The user's choice, set by the app. Read and written on the main thread.
    nonisolated(unsafe) public static var units: UnitSystem = .system

    public static func usesImperial(_ locale: Locale = .current) -> Bool {
        switch units {
        case .metric: return false
        case .imperial: return true
        case .system: return locale.measurementSystem == .us
        }
    }

    /// "2.50 km", "84 m", "35 cm"; or "1.2 mi", "350 ft", "8 in".
    public static func distance(meters m: Double, locale: Locale = .current) -> String {
        let value: Double, unit: UnitLength, digits: Int
        if usesImperial(locale) {
            let feet = m / 0.3048
            if feet >= 5280 { (value, unit) = (feet / 5280, .miles); digits = value >= 10 ? 1 : 2 }
            else if feet >= 1 { (value, unit) = (feet, .feet); digits = feet >= 10 ? 0 : 1 }
            else { (value, unit, digits) = (m / 0.0254, .inches, 0) }
        } else {
            if m >= 1000 { (value, unit) = (m / 1000, .kilometers); digits = value >= 10 ? 1 : 2 }
            else if m >= 1 { (value, unit) = (m, .meters); digits = m >= 10 ? 0 : 1 }
            else { (value, unit, digits) = (m * 100, .centimeters, 0) }
        }
        return Measurement(value: value, unit: unit).formatted(
            .measurement(width: .abbreviated, usage: .asProvided,
                         numberFormatStyle: .number.precision(.fractionLength(digits)))
            .locale(locale))
    }

    /// 0.42 -> "42%" ("42 %" in French, "%42" in Turkish).
    public static func percent(_ fraction: Double, locale: Locale = .current) -> String {
        fraction.formatted(.percent.precision(.fractionLength(0)).locale(locale))
    }

    /// Hour of day as the locale writes it: "2 PM", "14 Uhr", "14時".
    public static func hour(_ h: Int, locale: Locale = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC")!
        let date = cal.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: h))!
        var style = Date.FormatStyle.dateTime.hour().locale(locale)
        style.timeZone = cal.timeZone
        return date.formatted(style)
    }

    /// A number with one decimal while it is small, none once it is not: "1.5", "12".
    public static func factor(_ n: Double, locale: Locale = .current) -> String {
        n.formatted(.number.precision(.fractionLength(n < 9.95 ? 1 : 0)).locale(locale))
    }
}

/// Reminds the user to rest after a stretch of typing and pointing without a real pause.
public struct BreakTimer: Sendable {
    /// A pause this long ends the stretch.
    public var idleReset: TimeInterval
    private var start: TimeInterval?
    private var last: TimeInterval?

    public init(idleReset: TimeInterval = 5 * 60) { self.idleReset = idleReset }

    /// Call on every key press or click. True when `minutes` of activity have passed without a
    /// pause; the next reminder then needs another full stretch.
    public mutating func activity(at t: TimeInterval, minutes: Int) -> Bool {
        if let last, t - last < idleReset {} else { start = t }
        last = t
        guard minutes > 0, let start, t - start >= Double(minutes) * 60 else { return false }
        self.start = t
        return true
    }

    /// Seconds until the next reminder while a stretch is going on; nil after a pause.
    public func remaining(at t: TimeInterval, minutes: Int) -> TimeInterval? {
        guard minutes > 0, let start, let last, t - last < idleReset else { return nil }
        return max(0, Double(minutes) * 60 - (t - start))
    }
}
