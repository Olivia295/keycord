import Foundation

/// Notices when input stops reaching Keycord while the devices are plainly in use: macOS still
/// moves the cursor and names the mouse or trackpad that sent each move, but no HID value from
/// that device arrives (after sleep, a macOS update, or a permission that broke).
public struct InputWatchdog: Sendable {
    /// How long the cursor must keep moving with the device's HID input silent.
    public var window: TimeInterval = 30
    /// And with at least this many moves, so a few stray events never count.
    public var minimumEvents = 100
    private var lastHID: [String: TimeInterval] = [:]
    private var silent: [String: (since: TimeInterval, count: Int)] = [:]

    public init() {}

    /// A movement value (Generic Desktop page: X, Y, wheel) from the device reached Keycord.
    /// Clicks prove nothing about movement and are not passed here.
    public mutating func hid(device: String, at t: TimeInterval) {
        lastHID[device] = t
        silent[device] = nil
    }

    /// A cursor move or scroll macOS says came from `device` (not momentum). True when input has
    /// stopped. Only devices whose movement values were seen before are judged, so one that never
    /// sends them here (or a cursor moved from another Mac) is never reported.
    public mutating func screenEvent(device: String, at t: TimeInterval) -> Bool {
        guard let last = lastHID[device] else { return false }
        guard t - last >= 2 else { silent[device] = nil; return false }
        var s = silent[device] ?? (t, 0)
        s.count += 1
        silent[device] = s
        return t - s.since >= window && s.count >= minimumEvents
    }

    /// After restarting the HID listeners: judge again from now.
    public mutating func restarted() { silent = [:] }
}

/// One backup a day in the data folder's Backups folder, kept for a week, so a bad restore,
/// a reset or a damaged file can be undone.
public enum AutoBackup {
    public static let keep = 7
    static let prefix = "Keycord ", suffix = ".json"

    public static func fileName(for date: Date = Date(), calendar: Calendar = .current) -> String {
        prefix + KeyStats.dayKey(calendarDay: date, calendar: calendar) + suffix
    }

    /// "yyyy-MM-dd" of a backup's file name; nil for any other file.
    public static func day(of fileName: String) -> String? {
        guard fileName.hasPrefix(prefix), fileName.hasSuffix(suffix) else { return nil }
        let day = String(fileName.dropFirst(prefix.count).dropLast(suffix.count))
        guard day.count == 10, day.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else { return nil }
        return day
    }

    /// Backups only, newest first.
    public static func newestFirst(_ fileNames: [String]) -> [String] {
        fileNames.filter { day(of: $0) != nil }.sorted { day(of: $0)! > day(of: $1)! }
    }

    /// Backups beyond the newest `keep`. Other files in the folder are never touched.
    public static func expired(_ fileNames: [String], keep: Int = keep) -> [String] {
        Array(newestFirst(fileNames).dropFirst(keep))
    }
}

extension KeyStats {
    /// Forgets an app in every device's per-app counts and names, for keys and clicks. Totals
    /// stay: they never recorded which app a press came from. Returns whether anything changed.
    @discardableResult
    public mutating func forgetApp(_ bundleID: String) -> Bool {
        var changed = false
        for id in devices.keys {
            var d = devices[id]!
            if d.apps.removeValue(forKey: bundleID) != nil { changed = true }
            if d.appNames.removeValue(forKey: bundleID) != nil { changed = true }
            if d.pointer?.apps.removeValue(forKey: bundleID) != nil { changed = true }
            devices[id] = d
        }
        return changed
    }
}
