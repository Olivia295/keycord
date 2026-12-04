import SwiftUI
import Charts
import KeycordCore

/// The Pointing page of a mouse, trackpad or laptop: clicks, buttons, where on screen,
/// cursor travel, scrolling and gestures.
struct PointerStatsContent: View {
    let deviceID: String
    let stats: DeviceStats
    let state: AppState
    var kind: DeviceKind = .mouse

    var body: some View {
        let p = stats.pointer ?? PointerStats()
        let ins = PointerInsights(p)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Tile(value: ins.clicksToday.formatted(), label: "clicks today", detail: String(localized: "\(ins.activeMinutesToday) active min"))
                Tile(value: ins.clicks.formatted(), label: "all time",
                     detail: stats.firstSeen.map { String(localized: "since \($0.formatted(.dateTime.month(.abbreviated).day()))") } ?? "")
                Tile(value: PointerInsights.distance(meters: ins.travelTodayMeters), label: "cursor today",
                     detail: String(localized: "\(PointerInsights.distance(meters: ins.travelMeters)) in all"))
                Tile(value: PointerInsights.distance(meters: ins.scrollTodayMeters), label: "scrolled today",
                     detail: String(localized: "\(PointerInsights.distance(meters: ins.scrollMeters)) in all"))
                Tile(value: Format.percent(ins.doubleClickShare), label: "double-clicks",
                     detail: ins.bestDay.map { String(localized: "best day \($0.count)") } ?? "")
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(alignment: .top, spacing: 16) {
                Card("When you click", caption: whenCaption(ins)) { PunchCard(cells: p.punchCard, unit: .clicks) }
                Card("Buttons", caption: buttonsCaption(ins)) {
                    RankedBars(items: ins.buttons.map { (PointerRecorder.buttonTitle($0.name), $0.count) }, mono: false, empty: "Fills in as you click")
                }
                .frame(width: 250)
            }
            Card("Where you click", caption: mapCaption(p)) { ClickMap(screens: p.screens) }
            HStack(alignment: .top, spacing: 16) {
                Card("Cursor travel", caption: Insights.travelComparison(meters: ins.travelMeters) ?? String(localized: "How far the cursor has moved on screen")) {
                    BigNumber(value: PointerInsights.distance(meters: ins.travelMeters),
                              note: String(localized: "Measured on the physical display, so a big monitor counts for more than a laptop screen."),
                              detail: ins.activeMinutesTotal > 0
                                ? String(localized: "\(PointerInsights.distance(meters: ins.travelMeters / Double(ins.activeMinutesTotal))) per active minute") : nil)
                }
                Card("Scrolling", caption: PointerInsights.scrollComparison(meters: ins.scrollMeters) ?? String(localized: "How far pages have moved under you")) {
                    BigNumber(value: PointerInsights.distance(meters: ins.scrollMeters),
                              note: kind == .mouse ? String(localized: "Wheel scrolling, measured in page distance on screen.")
                                                   : String(localized: "Includes momentum after you lift your fingers."),
                              detail: nil)
                }
            }
            HStack(alignment: .top, spacing: 16) {
                if !ins.gestures.isEmpty {
                    Card("Gestures", caption: String(localized: "Pinch, rotate, swipe and smart zoom")) {
                        RankedBars(items: ins.gestures.map { (PointerRecorder.gestureTitle($0.name), $0.count) }, mono: false)
                    }
                    .frame(width: 300)
                }
                Card("Apps", caption: kind == .mouse ? String(localized: "Where you click with this mouse") : String(localized: "Where you click with this trackpad")) {
                    RankedBars(items: p.apps.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(6)
                        .map { (stats.appNames[$0.key] ?? $0.key, $0.value) }, mono: false, empty: "Fills in as you click")
                }
            }
            Card("Last 6 months", caption: ins.clickDays == 0 ? String(localized: "Fills in as you click") : String(localized: "Clicked on \(ins.clickDays) days")) {
                CalendarHeatmap(daily: p.dailyClicks, unit: .clicks)
            }
            Label("Keycord keeps totals and a coarse click grid — never the cursor’s path. Everything stays on this Mac.", systemImage: "lock")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    func whenCaption(_ ins: PointerInsights) -> String {
        guard let h = ins.peakHour, let d = ins.peakWeekday else { return String(localized: "Fills in as you click") }
        return String(localized: "Busiest: \(Calendar.current.weekdaySymbols[d]) around \(Format.hour(h))")
    }

    func buttonsCaption(_ ins: PointerInsights) -> String {
        let total = ins.buttons.map(\.count).reduce(0, +)
        guard total > 0, let left = ins.buttons.first(where: { $0.name == "left" }) else { return String(localized: "Clicks per button") }
        return String(localized: "\(Format.percent(Double(left.count) / Double(total))) left clicks")
    }

    func mapCaption(_ p: PointerStats) -> String {
        guard let (name, grid) = p.screens.max(by: { $0.value.cells.reduce(0, +) < $1.value.cells.reduce(0, +) }),
              let zone = ClickMap.busiestZone(grid) else { return String(localized: "A coarse grid of each display, filled as you click") }
        return String(localized: "Busiest on \(name): \(zone.name), \(Format.percent(zone.share)) of clicks")
    }
}

struct BigNumber: View {
    let value: String
    let note: String
    let detail: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(value).font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
            Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if let detail {
                Divider().padding(.vertical, 4)
                Text(detail).font(.callout)
            }
        }
    }
}

/// Each display as a rounded rectangle at its own shape, cells shaded by clicks (one hue).
struct ClickMap: View {
    let screens: [String: ClickGrid]
    @State private var selected: String?

    var ordered: [(name: String, grid: ClickGrid)] {
        screens.map { ($0.key, $0.value) }.sorted { $0.grid.cells.reduce(0, +) > $1.grid.cells.reduce(0, +) }
    }

    var body: some View {
        let list = ordered
        if list.isEmpty {
            Text("Fills in as you click").font(.caption).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 80)
        } else {
            let current = list.first { $0.name == selected } ?? list[0]
            VStack(alignment: .leading, spacing: 10) {
                if list.count > 1 {
                    Picker("Display", selection: Binding(get: { current.name }, set: { selected = $0 })) {
                        ForEach(list, id: \.name) { Text($0.name).tag($0.name) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                grid(current.grid)
                    .frame(maxWidth: 620)
                    .id(current.name)
            }
        }
    }

    func grid(_ g: ClickGrid) -> some View {
        let maxV = max(g.cells.max() ?? 1, 1)
        let cols = ClickGrid.columns, rows = ClickGrid.rows
        return GeometryReader { geo in
            let gap: CGFloat = 1.5
            let cw = (geo.size.width - gap * CGFloat(cols - 1)) / CGFloat(cols)
            let ch = (geo.size.height - gap * CGFloat(rows - 1)) / CGFloat(rows)
            VStack(spacing: gap) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: gap) {
                        ForEach(0..<cols, id: \.self) { c in
                            let v = g.count(column: c, row: r)
                            RoundedRectangle(cornerRadius: 2)
                                .fill(v == 0 ? Viz.empty : Viz.ramp(sqrt(Double(v) / Double(maxV))))
                                .frame(width: cw, height: ch)
                                .help(CountUnit.clicks.amount(v))
                        }
                    }
                }
            }
        }
        .aspectRatio(CGFloat(max(g.width, 1)) / CGFloat(max(g.height, 1)), contentMode: .fit)
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator))
        .accessibilityLabel("Clicks across the display")
    }

    /// The busiest of nine zones (corners, edges, centre) and its share of clicks.
    static func busiestZone(_ g: ClickGrid) -> (name: String, share: Double)? {
        let total = g.cells.reduce(0, +)
        guard total > 0 else { return nil }
        func band(_ i: Int, _ n: Int) -> Int { i * 5 < n ? 0 : i * 5 >= n * 4 ? 2 : 1 }
        var zones = Array(repeating: 0, count: 9)
        for r in 0..<ClickGrid.rows { for c in 0..<ClickGrid.columns {
            zones[band(r, ClickGrid.rows) * 3 + band(c, ClickGrid.columns)] += g.count(column: c, row: r)
        } }
        let names = [String(localized: "the top-left corner"), String(localized: "the top edge"), String(localized: "the top-right corner"),
                     String(localized: "the left side"), String(localized: "the middle"), String(localized: "the right side"),
                     String(localized: "the bottom-left corner"), String(localized: "the bottom edge"), String(localized: "the bottom-right corner")]
        let i = zones.indices.max { zones[$0] < zones[$1] }!
        return (names[i], Double(zones[i]) / Double(total))
    }
}

// MARK: - Overview

/// Today across every device: keys and clicks, the split between typing and pointing,
/// the last two weeks, and each device's share.
struct OverviewPage: View {
    let state: AppState

    struct Row: Identifiable {
        let id: String
        let name: String
        let symbol: String
        let connected: Bool
        let keys: Int
        let clicks: Int
        let travel: Double
        let scroll: Double
    }

    var body: some View {
        let today = KeyStats.dayKey(Date())
        let all = state.stats.devices
        let keysToday = all.values.reduce(0) { $0 + ($1.daily[today] ?? 0) }
        let clicksToday = all.values.reduce(0) { $0 + ($1.pointer?.dailyClicks[today] ?? 0) }
        let travelToday = all.values.reduce(0.0) { $0 + ($1.pointer?.dailyTravelMM[today] ?? 0) } / 1000
        let scrollToday = all.values.reduce(0.0) { $0 + ($1.pointer?.dailyScrollMM[today] ?? 0) } / 1000
        let typingMin = all.values.reduce(0) { $0 + ($1.activeMinutes[today] ?? 0) }
        let pointingMin = all.values.reduce(0) { $0 + ($1.pointer?.activeMinutes[today] ?? 0) }
        let typingAll = all.values.reduce(0) { $0 + $1.activeMinutes.values.reduce(0, +) }
        let pointingAll = all.values.reduce(0) { $0 + ($1.pointer?.activeMinutes.values.reduce(0, +) ?? 0) }
        let rows = deviceRows(today)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    Tile(value: keysToday.formatted(), label: "keys today", detail: String(localized: "\(typingMin) min typing"))
                    Tile(value: clicksToday.formatted(), label: "clicks today", detail: String(localized: "\(pointingMin) min pointing"))
                    Tile(value: PointerInsights.distance(meters: travelToday), label: "cursor travel", detail: String(localized: "today"))
                    Tile(value: PointerInsights.distance(meters: scrollToday), label: "scrolled", detail: String(localized: "today"))
                    Tile(value: rows.filter { $0.connected }.count.formatted(), label: "devices connected",
                         detail: [String(localized: "\(state.keyboards.count) keyboards"),
                                  String(localized: "\(state.pointerDevices.count) pointing devices")].joined(separator: " · "))
                }
                .fixedSize(horizontal: false, vertical: true)
                Card("Typing and pointing", caption: splitCaption(typingMin, pointingMin)) {
                    VStack(alignment: .leading, spacing: 12) {
                        SplitBar(title: "Today", a: typingMin, b: pointingMin)
                        SplitBar(title: "All time", a: typingAll, b: pointingAll)
                        HStack(spacing: 16) {
                            LegendDot(color: Viz.series[0], label: "Typing (minutes with a key press)")
                            LegendDot(color: Viz.series[1], label: "Pointing (minutes with a click, scroll or move)")
                        }
                    }
                }
                HStack(alignment: .top, spacing: 16) {
                    Card("Keys per day", caption: String(localized: "Last 14 days, every keyboard")) {
                        DailyBars(days: dailySeries { $0.daily }, color: Viz.series[0], unit: .presses)
                    }
                    Card("Clicks per day", caption: String(localized: "Last 14 days, every mouse and trackpad")) {
                        DailyBars(days: dailySeries { $0.pointer?.dailyClicks ?? [:] }, color: Viz.series[1], unit: .clicks)
                    }
                }
                Card("Devices today", caption: rows.isEmpty ? String(localized: "Connect a keyboard or mouse to start") : String(localized: "Select a device in the sidebar for its own pages")) {
                    DeviceTable(rows: rows, select: { id in
                        let d = state.devices.first { $0.id == id }
                        state.show(id, d?.kind.isPointer == true ? .pointing : .typing)
                    })
                }
                allTime
                Label("Keycord keeps counts and distances only — no text, no key order, no cursor path. Nothing leaves this Mac.",
                      systemImage: "lock")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(20)
            .frame(maxWidth: 1000)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
        .navigationSubtitle(Date().formatted(date: .complete, time: .omitted))
    }

    var allTime: some View {
        let all = state.stats.devices.values
        let keys = all.reduce(0) { $0 + $1.total }
        let clicks = all.reduce(0) { $0 + ($1.pointer?.clicks ?? 0) }
        let travel = all.reduce(0.0) { $0 + ($1.pointer?.travelMM ?? 0) } / 1000
        let scroll = all.reduce(0.0) { $0 + ($1.pointer?.scrollMM ?? 0) } / 1000
        return Card("All time", caption: String(localized: "Every device Keycord has seen, connected or not")) {
            HStack(alignment: .top, spacing: 12) {
                Fact(value: keys.formatted(), label: "keys pressed", note: nil)
                Fact(value: clicks.formatted(), label: "clicks", note: nil)
                Fact(value: PointerInsights.distance(meters: travel), label: "cursor travel", note: Insights.travelComparison(meters: travel))
                Fact(value: PointerInsights.distance(meters: scroll), label: "scrolled", note: PointerInsights.scrollComparison(meters: scroll))
            }
        }
    }

    func splitCaption(_ typing: Int, _ pointing: Int) -> String {
        guard typing + pointing > 0 else { return String(localized: "Fills in as you type and click") }
        let t = Double(typing) / Double(typing + pointing)
        return t >= 0.5 ? String(localized: "Today, \(Format.percent(t)) of your active minutes had typing")
                        : String(localized: "Today, \(Format.percent(1 - t)) of your active minutes were spent pointing")
    }

    func dailySeries(_ pick: (DeviceStats) -> [String: Int]) -> [(day: Date, count: Int)] {
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        return (0..<14).reversed().map { back in
            let d = cal.date(byAdding: .day, value: -back, to: start)!
            let k = KeyStats.dayKey(d)
            return (d, state.stats.devices.values.reduce(0) { $0 + (pick($1)[k] ?? 0) })
        }
    }

    func deviceRows(_ today: String) -> [Row] {
        let connected = state.devices.map(\.id)
        let ids = connected + state.savedDeviceIDs
        return ids.compactMap { id in
            let s = state.stats.devices[id]
            let d = state.devices.first { $0.id == id }
            let row = Row(id: id, name: state.deviceName(id),
                          symbol: d.map { $0.transport == .builtIn ? "laptopcomputer" : $0.kind.symbol } ?? "keyboard",
                          connected: d != nil, keys: s?.daily[today] ?? 0, clicks: s?.pointer?.dailyClicks[today] ?? 0,
                          travel: (s?.pointer?.dailyTravelMM[today] ?? 0) / 1000, scroll: (s?.pointer?.dailyScrollMM[today] ?? 0) / 1000)
            // Unplugged devices only when used today; security keys only when counted.
            if d == nil && row.keys + row.clicks == 0 { return nil }
            if d?.kind == .securityKey && !state.isCounted(id) { return nil }
            return row
        }
    }
}

struct SplitBar: View {
    let title: LocalizedStringKey
    let a: Int
    let b: Int
    var body: some View {
        let total = a + b
        HStack(spacing: 10) {
            Text(title).font(.callout).frame(width: 64, alignment: .leading)
            GeometryReader { g in
                if total == 0 {
                    RoundedRectangle(cornerRadius: 4).fill(Viz.empty)
                } else {
                    let share = Double(a) / Double(total)
                    HStack(spacing: 2) {
                        if a > 0 { Rectangle().fill(Viz.series[0]).frame(width: max((g.size.width - 2) * share, 2)) }
                        if b > 0 { Rectangle().fill(Viz.series[1]) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                }
            }
            .frame(height: 10)
            Text(verbatim: total == 0 ? "–" : "\(Format.percent(Double(a) / Double(total))) · \(Format.percent(Double(b) / Double(total)))")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title) + Text(verbatim: ": ") + Text("Typing \(a) min · pointing \(b) min"))
    }
}

struct LegendDot: View {
    let color: Color
    let label: LocalizedStringKey
    var body: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 10, height: 10)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct Fact: View {
    let value: String
    let label: LocalizedStringKey
    let note: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 22, weight: .semibold, design: .rounded).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.callout.weight(.medium))
            Text(note ?? " ").font(.caption).foregroundStyle(.secondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// One bar per day, one hue; hover a day for its value.
struct DailyBars: View {
    let days: [(day: Date, count: Int)]
    let color: Color
    let unit: CountUnit
    @State private var hovered: Date?

    var body: some View {
        let cal = Calendar.current
        Chart(days, id: \.day) { d in
            BarMark(x: .value("Day", d.day, unit: .day), y: .value("Count", d.count), width: .ratio(0.6))
                .foregroundStyle(color.opacity(hovered == nil || cal.isDate(hovered!, inSameDayAs: d.day) ? 1 : 0.45))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3))
            if let h = hovered, cal.isDate(h, inSameDayAs: d.day) {
                RuleMark(x: .value("Day", d.day, unit: .day))
                    .foregroundStyle(.clear)
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(spacing: 0) {
                            Text(d.count.formatted()).font(.caption.weight(.semibold).monospacedDigit())
                            Text(d.day.formatted(.dateTime.weekday(.abbreviated).day())).font(.caption2).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(.background, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.separator))
                    }
            }
        }
        .chartXSelection(value: $hovered)
        .chartXAxis { AxisMarks(values: .stride(by: .day, count: 3)) { _ in AxisValueLabel(format: .dateTime.day().month(.abbreviated)) } }
        .chartYAxis { AxisMarks(values: .automatic(desiredCount: 3)) { AxisGridLine(); AxisValueLabel() } }
        .frame(height: 150)
        .overlay { if days.allSatisfy({ $0.count == 0 }) { Text(unit == .presses ? "No key presses yet" : "No clicks yet").font(.caption).foregroundStyle(.secondary) } }
    }
}

struct DeviceTable: View {
    let rows: [OverviewPage.Row]
    let select: (String) -> Void

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
            GridRow {
                Text("Device"); Text("Keys").gridColumnAlignment(.trailing); Text("Clicks").gridColumnAlignment(.trailing)
                Text("Cursor").gridColumnAlignment(.trailing); Text("Scrolled").gridColumnAlignment(.trailing)
            }
            .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(rows) { r in
                GridRow {
                    Button { select(r.id) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: r.symbol).frame(width: 18).foregroundStyle(.secondary)
                            Text(r.name).lineLimit(1)
                            if !r.connected { Text("not connected").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .buttonStyle(.plain)
                    Text(r.keys == 0 ? "–" : r.keys.formatted()).monospacedDigit()
                    Text(r.clicks == 0 ? "–" : r.clicks.formatted()).monospacedDigit()
                    Text(r.travel == 0 ? "–" : PointerInsights.distance(meters: r.travel)).monospacedDigit()
                    Text(r.scroll == 0 ? "–" : PointerInsights.distance(meters: r.scroll)).monospacedDigit()
                }
                .font(.callout)
            }
        }
    }
}
