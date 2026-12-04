import Foundation

/// Mouse and trackpad statistics for one device. Aggregates only, like the key counts: totals,
/// distances, a punch card and a coarse click grid per display. Never the pointer's path,
/// the time of a single click, or anything that could replay what was done.
public struct PointerStats: Codable, Equatable, Sendable {
    public var clicks = 0
    /// Button name ("left", "right", "middle", "back", "forward", "button 6") -> clicks.
    public var buttons: [String: Int] = [:]
    /// Second clicks of a double-click (and later clicks of a triple-click).
    public var doubleClicks = 0
    /// "yyyy-MM-dd" -> clicks that day.
    public var dailyClicks: [String: Int] = [:]
    /// 7 x 24 punch card of clicks: index = weekday(0 = Sunday) * 24 + hour.
    public var punchCard: [Int] = Array(repeating: 0, count: 168)
    /// Cursor travel, in millimetres of the physical display it crossed.
    public var travelMM: Double = 0
    public var dailyTravelMM: [String: Double] = [:]
    /// Content scrolled by wheel, trackpad and momentum, in millimetres of the display.
    public var scrollMM: Double = 0
    public var dailyScrollMM: [String: Double] = [:]
    /// Trackpad gesture name -> times (see `Gesture`).
    public var gestures: [String: Int] = [:]
    /// Display name -> clicks on a coarse grid of that display.
    public var screens: [String: ClickGrid] = [:]
    /// "yyyy-MM-dd" -> minutes with any click, scroll, gesture or cursor movement.
    public var activeMinutes: [String: Int] = [:]
    /// Bundle ID -> clicks while that app was in front. Names are in `DeviceStats.appNames`.
    public var apps: [String: Int] = [:]

    public init() {}

    enum CodingKeys: String, CodingKey {
        case clicks, buttons, doubleClicks, dailyClicks, punchCard, travelMM, dailyTravelMM, scrollMM, dailyScrollMM,
             gestures, screens, activeMinutes, apps
    }

    // Every field optional on load, so adding one later never drops existing data.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clicks = try c.decodeIfPresent(Int.self, forKey: .clicks) ?? 0
        buttons = try c.decodeIfPresent([String: Int].self, forKey: .buttons) ?? [:]
        doubleClicks = try c.decodeIfPresent(Int.self, forKey: .doubleClicks) ?? 0
        dailyClicks = try c.decodeIfPresent([String: Int].self, forKey: .dailyClicks) ?? [:]
        punchCard = DeviceStats.fixed(try c.decodeIfPresent([Int].self, forKey: .punchCard), 168)
        travelMM = try c.decodeIfPresent(Double.self, forKey: .travelMM) ?? 0
        dailyTravelMM = try c.decodeIfPresent([String: Double].self, forKey: .dailyTravelMM) ?? [:]
        scrollMM = try c.decodeIfPresent(Double.self, forKey: .scrollMM) ?? 0
        dailyScrollMM = try c.decodeIfPresent([String: Double].self, forKey: .dailyScrollMM) ?? [:]
        gestures = try c.decodeIfPresent([String: Int].self, forKey: .gestures) ?? [:]
        screens = try c.decodeIfPresent([String: ClickGrid].self, forKey: .screens) ?? [:]
        activeMinutes = try c.decodeIfPresent([String: Int].self, forKey: .activeMinutes) ?? [:]
        apps = try c.decodeIfPresent([String: Int].self, forKey: .apps) ?? [:]
    }

    public var isEmpty: Bool { clicks == 0 && travelMM == 0 && scrollMM == 0 && gestures.isEmpty }
}

/// Clicks on one display, counted in a fixed grid of cells (row 0 at the top).
public struct ClickGrid: Codable, Equatable, Sendable {
    public static let columns = 32
    public static let rows = 20
    /// Display size in points, so the grid can be drawn at the display's shape.
    public var width: Int
    public var height: Int
    public var cells: [Int]

    public init(width: Int, height: Int) {
        self.width = width; self.height = height
        cells = Array(repeating: 0, count: Self.columns * Self.rows)
    }

    /// x and y from 0 to 1, y measured from the top of the display.
    public mutating func add(x: Double, y: Double) {
        let c = min(max(Int(x * Double(Self.columns)), 0), Self.columns - 1)
        let r = min(max(Int(y * Double(Self.rows)), 0), Self.rows - 1)
        if cells.count != Self.columns * Self.rows { cells = Array(repeating: 0, count: Self.columns * Self.rows) }
        cells[r * Self.columns + c] += 1
    }

    public func count(column: Int, row: Int) -> Int { cells[safe: row * Self.columns + column] ?? 0 }
}

public enum Gesture: String, Sendable, CaseIterable {
    case pinch, rotate, swipe
    case smartZoom = "smart zoom"

    /// Shown to the user; the raw value is what is stored.
    public var title: String {
        switch self {
        case .pinch: return String(localized: "Pinch")
        case .rotate: return String(localized: "Rotate")
        case .swipe: return String(localized: "Swipe")
        case .smartZoom: return String(localized: "Smart zoom")
        }
    }
}

/// Where on which display a click landed.
public struct ScreenSpot: Sendable, Equatable {
    public var name: String
    public var width: Int
    public var height: Int
    /// 0...1 from the left edge and from the top edge.
    public var x: Double
    public var y: Double
    public init(name: String, width: Int, height: Int, x: Double, y: Double) {
        self.name = name; self.width = width; self.height = height; self.x = x; self.y = y
    }
}

public enum PointerAction: Sendable, Equatable {
    /// `button` as AppKit numbers it: 0 left, 1 right, 2 middle, 3 back, 4 forward.
    case click(button: Int, clickCount: Int, spot: ScreenSpot?)
    case move(mm: Double)
    case scroll(mm: Double)
    case gesture(Gesture)
}

/// Turns pointer actions into aggregates. The only state it keeps is the last active minute.
public struct PointerRecorder: Sendable {
    private var lastMinute: [String: Int] = [:]

    public init() {}

    public static func buttonName(_ n: Int) -> String {
        switch n {
        case 0: return "left"
        case 1: return "right"
        case 2: return "middle"
        case 3: return "back"
        case 4: return "forward"
        default: return "button \(n + 1)"
        }
    }

    /// The stored button name as the user reads it.
    public static func buttonTitle(_ stored: String) -> String {
        switch stored {
        case "left": return String(localized: "Left button")
        case "right": return String(localized: "Right button")
        case "middle": return String(localized: "Middle button")
        case "back": return String(localized: "Back button")
        case "forward": return String(localized: "Forward button")
        default:
            if let n = Int(stored.dropFirst("button ".count)) { return String(localized: "Button \(n)") }
            return stored
        }
    }

    /// The stored gesture name as the user reads it.
    public static func gestureTitle(_ stored: String) -> String { Gesture(rawValue: stored)?.title ?? stored }

    public mutating func record(_ action: PointerAction, device: String, at date: Date = Date(),
                                app: (bundleID: String, name: String)? = nil,
                                into stats: inout KeyStats, calendar: Calendar = .current) {
        if case .move(let mm) = action, mm <= 0 { return }
        if case .scroll(let mm) = action, mm <= 0 { return }
        let day = KeyStats.dayKey(date, calendar: calendar)
        let minute = Int(date.timeIntervalSince1970 / 60)
        let newMinute = lastMinute[device] != minute
        lastMinute[device] = minute
        stats.update(device) { s in
            if s.firstSeen == nil { s.firstSeen = date }
            var p = s.pointer ?? PointerStats()
            if newMinute { p.activeMinutes[day, default: 0] += 1 }
            switch action {
            case .click(let button, let clickCount, let spot):
                p.clicks += 1
                p.buttons[Self.buttonName(button), default: 0] += 1
                if clickCount >= 2 { p.doubleClicks += 1 }
                p.dailyClicks[day, default: 0] += 1
                let c = calendar.dateComponents([.weekday, .hour], from: date)
                if let wd = c.weekday, let h = c.hour { p.punchCard[(wd - 1) * 24 + h] += 1 }
                if let spot {
                    var grid = p.screens[spot.name] ?? ClickGrid(width: spot.width, height: spot.height)
                    grid.width = spot.width; grid.height = spot.height
                    grid.add(x: spot.x, y: spot.y)
                    p.screens[spot.name] = grid
                }
                if let app {
                    p.apps[app.bundleID, default: 0] += 1
                    s.appNames[app.bundleID] = app.name
                }
            case .move(let mm):
                p.travelMM += mm
                p.dailyTravelMM[day, default: 0] += mm
            case .scroll(let mm):
                p.scrollMM += mm
                p.dailyScrollMM[day, default: 0] += mm
            case .gesture(let g):
                p.gestures[g.rawValue, default: 0] += 1
            }
            s.pointer = p
        }
    }
}

/// Where an on-screen pointer event came from, as far as the event itself says.
public struct PointerOrigin: Sendable, Equatable {
    /// Registry ID of the HID event service that produced it (CGEvent field 87), if any.
    public var sender: UInt64?
    /// Posted by another app rather than the system's HID stack (source PID is not 0).
    public var synthesized: Bool
    /// A scroll event in a trackpad's momentum phase: the page coasting after the fingers lift.
    public var momentum: Bool

    public init(sender: UInt64? = nil, synthesized: Bool = false, momentum: Bool = false) {
        self.sender = sender; self.synthesized = synthesized; self.momentum = momentum
    }
}

/// Decides which mouse or trackpad an on-screen pointer event came from.
///
/// 1. Hardware events name their sender: the HID event service that produced them. `senders`
///    maps every service below each device's HID interfaces to the device, so these are exact.
/// 2. A trackpad's momentum scrolling continues the gesture of the device that last scrolled
///    with a known sender, even when another device moves meanwhile.
/// 3. Events another app posts carry no sender. Mouse utilities do this: Logitech Options+ with
///    smooth scrolling takes the wheel over and posts its own scroll events. The device whose HID
///    values arrived closest in time made them; failing that, the mouse used most recently.
/// 4. Anything else goes by HID timing, then to the first fallback (a trackpad) that has not
///    shown HID activity of its own.
public struct PointerAttribution: Sendable {
    public var window: TimeInterval
    /// Event service registry ID -> device ID.
    public var senders: [UInt64: String] = [:]
    private var last: [String: TimeInterval] = [:]
    private var lastScroller: String?
    public private(set) var reportsHID: Set<String> = []

    public init(window: TimeInterval = 0.25) { self.window = window }

    public mutating func activity(device: String, at time: TimeInterval) {
        last[device] = time
        reportsHID.insert(device)
    }

    /// `fallbacks` in order of preference: external trackpads, the built-in trackpad, a lone mouse.
    /// `mice`: devices that can be the source of a utility's posted scroll events.
    public mutating func device(at time: TimeInterval, origin: PointerOrigin = PointerOrigin(), isScroll: Bool = false,
                                fallbacks: [String], mice: [String] = []) -> String? {
        if let sender = origin.sender, let device = senders[sender] {
            // Exact. Also counts as "used recently", which rule 3 relies on.
            last[device] = max(last[device] ?? 0, time)
            if isScroll { lastScroller = device }
            return device
        }
        if origin.momentum, !origin.synthesized, let device = lastScroller { return device }
        return guess(at: time, fallbacks: fallbacks, synthesized: origin.synthesized, mice: mice)
    }

    /// Rules 3 and 4, for events that do not name a known sender.
    public func guess(at time: TimeInterval, fallbacks: [String], synthesized: Bool = false, mice: [String] = []) -> String? {
        let near = last.filter { abs($0.value - time) <= window && reportsHID.contains($0.key) }
        if let best = near.min(by: { abs($0.value - time) < abs($1.value - time) }) { return best.key }
        if synthesized {
            if let recent = last.filter({ mice.contains($0.key) }).max(by: { $0.value < $1.value }) { return recent.key }
            if mice.count == 1 { return mice[0] }
        }
        return fallbacks.first { !reportsHID.contains($0) } ?? (fallbacks.count == 1 ? fallbacks[0] : nil)
    }
}

/// Everything the pointer pages show, derived from one device's `PointerStats`.
public struct PointerInsights: Sendable {
    public var clicks: Int
    public var clicksToday: Int
    public var travelMeters: Double
    public var travelTodayMeters: Double
    public var scrollMeters: Double
    public var scrollTodayMeters: Double
    public var activeMinutesToday: Int
    public var activeMinutesTotal: Int
    /// Share of clicks that were the second click of a double-click.
    public var doubleClickShare: Double
    /// Left, right, middle, back, forward, then any other buttons; zero counts left out.
    public var buttons: [(name: String, count: Int)]
    public var gestures: [(name: String, count: Int)]
    public var peakHour: Int?
    public var peakWeekday: Int?
    public var clickDays: Int
    public var currentStreak: Int
    public var bestDay: (day: String, count: Int)?

    public init(_ p: PointerStats, now: Date = Date(), calendar: Calendar = .current) {
        let today = KeyStats.dayKey(now, calendar: calendar)
        clicks = p.clicks
        clicksToday = p.dailyClicks[today] ?? 0
        travelMeters = p.travelMM / 1000
        travelTodayMeters = (p.dailyTravelMM[today] ?? 0) / 1000
        scrollMeters = p.scrollMM / 1000
        scrollTodayMeters = (p.dailyScrollMM[today] ?? 0) / 1000
        activeMinutesToday = p.activeMinutes[today] ?? 0
        activeMinutesTotal = p.activeMinutes.values.reduce(0, +)
        doubleClickShare = p.clicks > 0 ? Double(p.doubleClicks) / Double(p.clicks) : 0
        let order = ["left", "right", "middle", "back", "forward"]
        buttons = p.buttons.filter { $0.value > 0 }.sorted {
            let a = order.firstIndex(of: $0.key) ?? order.count, b = order.firstIndex(of: $1.key) ?? order.count
            return a != b ? a < b : $0.key.localizedStandardCompare($1.key) == .orderedAscending
        }.map { ($0.key, $0.value) }
        gestures = p.gestures.filter { $0.value > 0 }.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
            .map { ($0.key, $0.value) }
        let byHour = (0..<24).map { h in (0..<7).reduce(0) { $0 + p.punchCard[$1 * 24 + h] } }
        let byDay = (0..<7).map { d in p.punchCard[(d * 24)..<(d * 24 + 24)].reduce(0, +) }
        peakHour = byHour.max().flatMap { $0 > 0 ? byHour.firstIndex(of: $0) : nil }
        peakWeekday = byDay.max().flatMap { $0 > 0 ? byDay.firstIndex(of: $0) : nil }
        clickDays = p.dailyClicks.filter { $0.value > 0 }.count
        currentStreak = Insights.streaks(p.dailyClicks, now: now, calendar: calendar).current
        bestDay = p.dailyClicks.filter { $0.value > 0 }.max { $0.value != $1.value ? $0.value < $1.value : $0.key > $1.key }
            .map { ($0.key, $0.value) }
    }

    /// A playful comparison for scrolling, by the height of famous buildings and mountains.
    public static func scrollComparison(meters: Double, locale: Locale = .current) -> String? {
        let landmarks: [(id: String, height: Double)] = [("everest", 8849), ("burj", 828), ("eiffel", 330),
                                                         ("liberty", 93), ("whale", 25)]
        guard let (id, h) = landmarks.first(where: { meters >= $0.height }) else { return nil }
        let n = meters / h
        let x = n.formatted(.number.precision(.fractionLength(n < 1.95 ? 1 : 0)).locale(locale))
        switch id {
        case "everest": return String(localized: "\(x)× the height of Mount Everest")
        case "burj": return String(localized: "\(x)× the height of the Burj Khalifa")
        case "eiffel": return String(localized: "\(x)× the height of the Eiffel Tower")
        case "liberty": return String(localized: "\(x)× the height of the Statue of Liberty")
        default: return String(localized: "\(x)× the length of a blue whale")
        }
    }

    /// "1.2 km", "84 m", "35 cm", or miles, feet and inches, as the user chose.
    public static func distance(meters m: Double) -> String { Format.distance(meters: m) }
}

extension StatsExport {
    /// `date,clicks,cursor_m,scroll_m`, oldest first.
    public static func pointerDailyCSV(_ p: PointerStats) -> String {
        var out = "date,clicks,cursor_m,scroll_m\n"
        let days = Set(p.dailyClicks.keys).union(p.dailyTravelMM.keys).union(p.dailyScrollMM.keys).sorted()
        for day in days {
            out += "\(day),\(p.dailyClicks[day] ?? 0),"
                + String(format: "%.2f,%.2f", (p.dailyTravelMM[day] ?? 0) / 1000, (p.dailyScrollMM[day] ?? 0) / 1000) + "\n"
        }
        return out
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
