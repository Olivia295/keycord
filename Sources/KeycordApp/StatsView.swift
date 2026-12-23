import SwiftUI
import Charts
import KeycordCore

/// Validated categorical slots (dataviz reference palette; light/dark steps chosen separately).
enum Viz {
    static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { a in
            let v = a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255,
                           blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
    static let series: [Color] = [dynamic(0x2a78d6, 0x3987e5), dynamic(0xeb6834, 0xd95926),
                                  dynamic(0x1baf7a, 0x199e70), dynamic(0xeda100, 0xc98500)]
    static let left = series[0]
    static let right = series[1]
    /// Sequential magnitude: one hue (slot 1), more opaque = more.
    static func ramp(_ t: Double) -> Color { series[0].opacity(0.12 + 0.88 * t) }
    static let empty = Color.secondary.opacity(0.12)
}

struct StatsContent: View {
    let deviceID: String
    let stats: DeviceStats
    let state: AppState

    var body: some View {
        let ins = Insights(stats)
        VStack(alignment: .leading, spacing: 16) {
            heroRow(ins)
            HStack(alignment: .top, spacing: 16) {
                Card("When you type", caption: whenCaption(ins)) { PunchCard(cells: stats.punchCard, unit: .presses) }
                Card("Typing speed", caption: speedCaption(ins)) { WPMChart(stats: stats, ins: ins) }
                    .frame(width: 250)
            }
            HStack(alignment: .top, spacing: 16) {
                Card("Hands & fingers (estimate)", caption: handsCaption(ins)) { HandsView(load: ins.load) }
                Card("Finger travel (estimate)", caption: Insights.travelComparison(meters: ins.load.travelMeters) ?? String(localized: "If every key were touch-typed")) {
                    TravelView(ins: ins)
                }
                .frame(width: 250)
            }
            HStack(alignment: .top, spacing: 16) {
                Card("Shortcuts", caption: String(localized: "Most used ⌘ / ⌃ / ⌥ combinations")) {
                    RankedBars(items: ins.topShortcuts.map { (KeyNames.displayShortcut($0.label), $0.count) }, mono: true)
                }
                Card("Apps", caption: String(localized: "Where you type on this keyboard")) {
                    RankedBars(items: ins.topApps.map { ($0.name, $0.count) }, mono: false)
                }
            }
            Card("Key heatmap", caption: String(localized: "Presses per key · \(Format.percent(ins.correctionRate)) of presses are corrections (⌫ / ⌦)")) {
                Heatmap(stats: stats, rows: state.heatmapRows(for: deviceID), color: Viz.ramp).frame(maxWidth: 620)
            }
            Card("Last 6 months", caption: calendarCaption) { CalendarHeatmap(daily: stats.daily, unit: .presses) }
            if state.stats.devices.values.filter({ $0.total > 0 }).count > 1 {
                Card("Your keyboards", caption: String(localized: "Lifetime odometer for every keyboard Keycord has seen")) {
                    KeyboardOdometer(state: state, current: deviceID)
                }
            }
            if !ins.profileShares.isEmpty || ins.depthPresses > 0 {
                HStack(alignment: .top, spacing: 16) {
                    if !ins.profileShares.isEmpty {
                        Card("Profiles", caption: String(localized: "Presses on each Wooting profile")) {
                            ProfileSplit(shares: ins.profileShares, name: { state.profileName(deviceID, $0) })
                        }
                    }
                    if ins.depthPresses > 0 {
                        Card("Press depth", caption: depthCaption(ins)) { DepthChart(stats: stats) }
                    }
                }
            }
            Label("Keycord keeps counts only — no key order, no text. Everything stays on this Mac.", systemImage: "lock")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    // MARK: Hero

    func heroRow(_ ins: Insights) -> some View {
        HStack(spacing: 12) {
            Tile(value: ins.today.formatted(), label: "today", detail: String(localized: "\(ins.activeMinutesToday) active min"))
            Tile(value: ins.total.formatted(), label: "all time",
                 detail: stats.firstSeen.map { String(localized: "since \($0.formatted(.dateTime.month(.abbreviated).day()))") } ?? "")
            Tile(value: ins.currentStreak.formatted(), label: "day streak",
                 detail: String(localized: "longest \(ins.longestStreak)"))
            Tile(value: ins.bestDay.map { $0.count.formatted() } ?? "–", label: "best day",
                 detail: ins.bestDay.map { Self.prettyDay($0.day) } ?? "")
            Tile(value: ins.typicalWPM.map { $0.formatted() } ?? "–", label: "typical WPM",
                 detail: ins.bestWPM.map { String(localized: "best \($0)") } ?? String(localized: "type a sentence"))
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    static func prettyDay(_ key: String) -> String {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, let d = Calendar.current.date(from: DateComponents(year: p[0], month: p[1], day: p[2])) else { return key }
        return d.formatted(.dateTime.month(.abbreviated).day())
    }

    // MARK: Captions — each card answers one question in words first.

    var calendarCaption: String {
        let days = stats.daily.filter { $0.value > 0 }.count
        return days == 0 ? String(localized: "Fills in as you type") : String(localized: "Typed on \(days) days")
    }

    func whenCaption(_ ins: Insights) -> String {
        guard let h = ins.peakHour, let d = ins.peakWeekday else { return String(localized: "Fills in as you type") }
        return String(localized: "Busiest: \(Calendar.current.weekdaySymbols[d]) around \(Format.hour(h))")
    }

    func speedCaption(_ ins: Insights) -> String {
        ins.bursts == 0 ? String(localized: "Rated from bursts of 25+ characters") : String(localized: "\(ins.bursts) typing bursts rated")
    }

    func handsCaption(_ ins: Insights) -> String {
        let l = ins.load
        guard l.left + l.right > 0 else { return String(localized: "Fills in as you type") }
        let lp = Int((l.leftShare * 100).rounded())
        let home = Format.percent(l.homeRowShare)
        if lp == 50 { return String(localized: "With touch typing: evenly split · home row \(home)") }
        if lp > 50 { return String(localized: "With touch typing: left hand \(Format.percent(l.leftShare)) · home row \(home)") }
        return String(localized: "With touch typing: right hand \(Format.percent(1 - l.leftShare)) · home row \(home)")
    }

    func depthCaption(_ ins: Insights) -> String {
        guard let avg = ins.averageDepth, let b = ins.bottomOutRate else { return "" }
        return String(localized: "Average \(Format.percent(avg)) of travel · bottomed out \(Format.percent(b)) of the time")
    }
}

// MARK: - Building blocks

struct Card<Content: View>: View {
    let title: LocalizedStringKey
    let caption: String
    @ViewBuilder let content: Content
    init(_ title: LocalizedStringKey, caption: String, @ViewBuilder content: () -> Content) {
        self.title = title; self.caption = caption; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(caption).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Tile: View {
    let value: String
    let label: LocalizedStringKey
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 26, weight: .semibold, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.callout.weight(.medium)).lineLimit(2)
            // Two lines: translations run longer than English. Rows of tiles keep one height.
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}

/// What a count is of, for tooltips and accessibility labels.
enum CountUnit {
    case presses, clicks
    func amount(_ n: Int) -> String {
        switch self {
        case .presses: String(localized: "\(n) presses")
        case .clicks: String(localized: "\(n) clicks")
        }
    }
}

/// 7 × 24 grid of counts by weekday and hour, one sequential hue.
struct PunchCard: View {
    /// index = weekday(0 = Sunday) * 24 + hour
    let cells: [Int]
    let unit: CountUnit
    static let labelWidth: CGFloat = 16
    static let gap: CGFloat = 2

    var body: some View {
        let maxV = max(cells.max() ?? 1, 1)
        let symbols = Calendar.current.veryShortWeekdaySymbols
        let first = Calendar.current.firstWeekday - 1
        GeometryReader { g in
            // One cell size for cells and hour labels alike, so they stay aligned.
            let cell = max((g.size.width - Self.labelWidth - Self.gap * 24) / 24, 4)
            VStack(alignment: .leading, spacing: Self.gap) {
                ForEach(0..<7, id: \.self) { i in
                    let d = (first + i) % 7
                    HStack(spacing: Self.gap) {
                        Text(symbols[d]).font(.caption2).foregroundStyle(.secondary).frame(width: Self.labelWidth, alignment: .leading)
                        ForEach(0..<24, id: \.self) { h in
                            let v = cells[safe: d * 24 + h] ?? 0
                            RoundedRectangle(cornerRadius: 2)
                                .fill(v == 0 ? Viz.empty : Viz.ramp(sqrt(Double(v) / Double(maxV))))
                                .frame(width: cell, height: cell)
                                .help("\(Calendar.current.weekdaySymbols[d]) \(Format.hour(h)): \(unit.amount(v))")
                        }
                    }
                }
                HStack(spacing: Self.gap) {
                    Color.clear.frame(width: Self.labelWidth, height: 12)
                    ForEach(0..<24, id: \.self) { h in
                        Color.clear.frame(width: cell, height: 12).overlay(alignment: .leading) {
                            if h % 6 == 0 {
                                Text(verbatim: Format.hour(h)).font(.caption2).foregroundStyle(.secondary).fixedSize()
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(2.9, contentMode: .fit)
        .accessibilityLabel(unit == .presses ? Text("Presses by weekday and hour") : Text("Clicks by weekday and hour"))
    }
}

struct WPMChart: View {
    let stats: DeviceStats
    let ins: Insights
    var body: some View {
        let data = stats.wpmBuckets.enumerated().map { (wpm: $0.offset * 10, n: $0.element) }
        let last = max((data.lastIndex { $0.n > 0 } ?? 8) + 2, 10)
        Chart(Array(data.prefix(min(last, data.count))), id: \.wpm) { d in
            RectangleMark(xStart: .value("WPM", d.wpm + 1), xEnd: .value("WPM", d.wpm + 9),
                          yStart: .value("Bursts", 0), yEnd: .value("Bursts", d.n))
                .foregroundStyle(Viz.series[0])
                .cornerRadius(2)
        }
        .chartXAxis { AxisMarks(values: .stride(by: 20)) { AxisValueLabel() } }
        .chartYAxis(.hidden)
        .chartXAxisLabel("words per minute", alignment: .center)
        .frame(height: 130)
        .overlay { if ins.bursts == 0 { Text("No rated bursts yet").font(.caption).foregroundStyle(.secondary) } }
    }
}

/// Presses per hand and finger if every key were touch-typed. Keycord knows which key was pressed,
/// not which finger pressed it, so this is an estimate and says so.
struct HandsView: View {
    let load: Ergonomics.Load
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Left vs right share, labelled directly.
            GeometryReader { g in
                let w = g.size.width
                HStack(spacing: 2) {
                    Rectangle().fill(Viz.left).frame(width: max((w - 2) * load.leftShare, 0))
                    Rectangle().fill(Viz.right)
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 10)
            HStack {
                Text("Left \(Format.percent(load.leftShare))").font(.caption.weight(.medium))
                Spacer()
                Text("Right \(Format.percent(1 - load.leftShare))").font(.caption.weight(.medium))
            }

            let fingers = Finger.allCases.map { (f: $0, n: load.fingers[$0] ?? 0) }
            Chart(fingers, id: \.f) { d in
                BarMark(x: .value("Finger", d.f.shortName), y: .value("Presses", d.n), width: .ratio(0.7))
                    .foregroundStyle(by: .value("Hand", d.f.hand == .left ? "L" : "R"))
                    .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
            }
            .chartForegroundStyleScale(["L": Viz.left, "R": Viz.right])
            .chartLegend(.hidden)   // the split bar above already labels both hands
            .chartYAxis(.hidden)
            .chartXAxis { AxisMarks { AxisValueLabel(orientation: .verticalReversed).font(.caption2) } }
            .frame(height: 150)

            HStack(spacing: 6) {
                ForEach(KeyboardLayout.Row.allCases, id: \.self) { r in
                    let total = max(load.rows.values.reduce(0, +), 1)
                    VStack(spacing: 1) {
                        Text(verbatim: Format.percent(Double(load.rows[r] ?? 0) / Double(total)))
                            .font(.callout.weight(.semibold).monospacedDigit())
                        Text(r.title).font(.caption2).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            // The keys are measured; hands and fingers are not. Say so where the numbers are.
            Text("Worked out from the keys you press and the standard touch-typing chart. Keycord can’t see which hand or finger presses a key.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Finger travel if every press were touch-typed: an estimate, never a measurement.
struct TravelView: View {
    let ins: Insights
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            let m = ins.load.travelMeters
            Text(verbatim: Format.distance(meters: m))
                .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
            Text("From the home keys and back for every press, on a 19.05 mm key grid. Your real movement may differ.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let pace = ins.pace {
                Divider().padding(.vertical, 4)
                Text("\(Int(pace.rounded())) presses per active minute").font(.callout)
                Text("\(ins.activeMinutesTotal) active minutes in total").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

/// Horizontal ranked bars: a label, a single-hue bar, the value in text ink.
struct RankedBars: View {
    let items: [(String, Int)]
    let mono: Bool
    var empty: LocalizedStringKey = "Fills in as you type"
    var body: some View {
        let maxV = max(items.map(\.1).max() ?? 1, 1)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 8) {
                    Text(item.0).font(mono ? .callout.monospaced() : .callout).lineLimit(1)
                        .frame(width: 110, alignment: .leading)
                    GeometryReader { g in
                        RoundedRectangle(cornerRadius: 3).fill(Viz.series[0])
                            .frame(width: max(g.size.width * Double(item.1) / Double(maxV), 3))
                    }
                    .frame(height: 8)
                    Text(item.1.formatted()).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        .frame(width: 44, alignment: .trailing)
                }
            }
            if items.isEmpty {
                Text(empty).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct ProfileSplit: View {
    let shares: [(profile: Int, count: Int)]
    let name: (Int) -> String
    var body: some View {
        let total = max(shares.map(\.count).reduce(0, +), 1)
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                HStack(spacing: 2) {
                    ForEach(shares, id: \.profile) { s in
                        Rectangle().fill(Viz.series[s.profile % 4])
                            .frame(width: max((g.size.width - Double(shares.count - 1) * 2) * Double(s.count) / Double(total), 2))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 10)
            // Legend with values: identity is never colour alone.
            ForEach(shares, id: \.profile) { s in
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 2).fill(Viz.series[s.profile % 4]).frame(width: 10, height: 10)
                    Text(name(s.profile)).font(.callout)
                    Spacer()
                    Text(verbatim: "\(Format.percent(Double(s.count) / Double(total))) · \(s.count.formatted())")
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct DepthChart: View {
    let stats: DeviceStats
    var body: some View {
        let data = stats.depthBuckets.enumerated().map { (pct: $0.offset * 5, n: $0.element) }
        Chart(data, id: \.pct) { d in
            RectangleMark(xStart: .value("Depth", Double(d.pct) + 0.5), xEnd: .value("Depth", Double(d.pct) + 4.5),
                          yStart: .value("Presses", 0), yEnd: .value("Presses", d.n))
                .foregroundStyle(Viz.series[0])
                .cornerRadius(2)
        }
        .chartXScale(domain: 0...100)
        .chartXAxis { AxisMarks(values: [0, 25, 50, 75, 100]) { v in AxisValueLabel { Text(verbatim: Format.percent(Double(v.as(Int.self) ?? 0) / 100)) } } }
        .chartYAxis(.hidden)
        .chartXAxisLabel("deepest point of each press (share of full travel)", alignment: .center)
        .frame(height: 130)
    }
}


/// GitHub-style calendar of the last 26 weeks, one sequential hue.
struct CalendarHeatmap: View {
    /// "yyyy-MM-dd" -> count
    let daily: [String: Int]
    let unit: CountUnit
    static let weeks = 26

    var body: some View {
        let cal = Calendar.current
        let today = KeyStats.calendarDay()
        // Start on the first weekday of the week 25 weeks ago.
        let weekStart = cal.dateInterval(of: .weekOfYear, for: today)?.start ?? today
        let start = cal.date(byAdding: .weekOfYear, value: -(Self.weeks - 1), to: weekStart)!
        let maxV = max(daily.values.max() ?? 1, 1)
        GeometryReader { g in
            let cell = min(max((g.size.width - 2 * CGFloat(Self.weeks)) / CGFloat(Self.weeks), 4), 16)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    ForEach(0..<Self.weeks, id: \.self) { w in
                        let d = cal.date(byAdding: .weekOfYear, value: w, to: start)!
                        let showMonth = cal.component(.day, from: d) <= 7
                        Color.clear.frame(width: cell, height: 12).overlay(alignment: .leading) {
                            if showMonth {
                                Text(d.formatted(.dateTime.month(.abbreviated))).font(.caption2).foregroundStyle(.secondary).fixedSize()
                            }
                        }
                    }
                }
                HStack(spacing: 2) {
                    ForEach(0..<Self.weeks, id: \.self) { w in
                        VStack(spacing: 2) {
                            ForEach(0..<7, id: \.self) { i in
                                let day = cal.date(byAdding: .day, value: w * 7 + i, to: start)!
                                let v = daily[KeyStats.dayKey(calendarDay: day)] ?? 0
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(day > today ? Color.clear : v == 0 ? Viz.empty : Viz.ramp(sqrt(Double(v) / Double(maxV))))
                                    .frame(width: cell, height: cell)
                                    .help("\(day.formatted(date: .abbreviated, time: .omitted)): \(unit.amount(v))")
                            }
                        }
                    }
                }
            }
        }
        .frame(height: 12 + 2 + 7 * 18)
        .accessibilityLabel(unit == .presses ? Text("Daily presses over the last six months") : Text("Daily clicks over the last six months"))
    }
}

/// Every keyboard with stats, connected or not: lifetime presses, days used, first and last use.
struct KeyboardOdometer: View {
    let state: AppState
    let current: String

    var body: some View {
        let rows = state.stats.devices.filter { $0.value.total > 0 }.map { id, s -> (id: String, s: DeviceStats, first: String?, last: String?) in
            let active = s.daily.filter { $0.value > 0 }.keys
            // Earlier of the first recorded press and the earliest active day.
            let firstSeenKey = s.firstSeen.map { KeyStats.dayKey($0) }
            let first = [firstSeenKey, active.min()].compactMap { $0 }.min()
            return (id, s, first, active.max())
        }.sorted { $0.s.total > $1.s.total }
        let total = max(rows.map(\.s.total).reduce(0, +), 1)
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                Text("Keyboard"); Text("Presses"); Text("Share"); Text("Days used"); Text("First seen"); Text("Last used")
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows, id: \.id) { r in
                GridRow {
                    HStack(spacing: 6) {
                        Circle().fill(state.devices.contains { $0.id == r.id } ? Color.green : Color.secondary.opacity(0.4))
                            .frame(width: 6, height: 6)
                            .help(state.devices.contains { $0.id == r.id } ? "Connected" : "Not connected")
                        Text(state.deviceName(r.id)).fontWeight(r.id == current ? .semibold : .regular).lineLimit(1)
                    }
                    Text(r.s.total.formatted()).monospacedDigit()
                    Text(verbatim: Format.percent(Double(r.s.total) / Double(total))).monospacedDigit()
                    Text(verbatim: r.s.daily.filter { $0.value > 0 }.count.formatted()).monospacedDigit()
                    Text(r.first.map(StatsContent.prettyDay) ?? "–")
                    Text(r.last.map(StatsContent.prettyDay) ?? "–")
                }
                .font(.callout)
            }
        }
    }
}
