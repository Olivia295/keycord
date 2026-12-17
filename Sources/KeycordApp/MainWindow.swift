import SwiftUI
import UniformTypeIdentifiers
import KeycordCore

enum SidebarItem: Hashable {
    case overview
    case device(String)
    case settings(SettingsPane)
}

enum DevicePane: String, CaseIterable, Identifiable {
    case typing = "Typing"
    case pointing = "Pointing"
    case setup = "Setup"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .typing: String(localized: "Typing")
        case .pointing: String(localized: "Pointing")
        case .setup: String(localized: "Setup")
        }
    }
}

/// The Keycord window: an overview, then every keyboard, mouse and trackpad in a sidebar,
/// each with its own pages. The menu bar keeps only quick controls.
struct MainWindow: View {
    @Bindable var state: AppState

    var body: some View {
        NavigationSplitView {
            Sidebar(state: state)
                .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 340)
        } detail: {
            switch state.windowSelection {
            case .overview?, nil: OverviewPage(state: state)
            case .device(let id)?: DevicePage(id: id, state: state)
            case .settings(let pane)?: SettingsPage(pane: pane, state: state)
            }
        }
        .frame(minWidth: 960, minHeight: 600)
        .onAppear {
            if state.windowSelection == nil { state.windowSelection = Self.defaultSelection(state) }
            // A Dock icon and app menu while the window is open; back to menu bar only after,
            // unless the user keeps Keycord in the Dock.
            state.mainWindowOpen = true
            NSApp.activate(ignoringOtherApps: true)
        }
        .onDisappear { state.mainWindowOpen = false }
        .sheet(isPresented: Binding(get: { !state.settings.welcomeDone && !state.simulated }, set: { if !$0 { state.finishWelcome() } })) {
            WelcomeSheet(state: state)
        }
    }

    static func defaultSelection(_ state: AppState) -> SidebarItem { .overview }
}

// MARK: - Sidebar

struct Sidebar: View {
    @Bindable var state: AppState

    var body: some View {
        List(selection: $state.windowSelection) {
            Section {
                SidebarRow(title: String(localized: "Overview"), symbol: "square.grid.2x2", detail: overviewDetail, count: 0)
                    .tag(SidebarItem.overview)
            }
            Section("Keyboards") {
                if state.keyboards.isEmpty {
                    Text("No keyboard connected").foregroundStyle(.secondary)
                }
                ForEach(state.keyboards) { d in row(d) }
            }
            if !state.pointerDevices.isEmpty {
                Section("Mice & trackpads") {
                    ForEach(state.pointerDevices) { d in row(d) }
                }
            }
            if !state.otherDevices.isEmpty {
                Section("Other devices") {
                    ForEach(state.otherDevices) { d in row(d).opacity(0.7) }
                }
            }
            if !state.savedDeviceIDs.isEmpty {
                Section("Not connected") {
                    ForEach(state.savedDeviceIDs, id: \.self) { id in
                        let keys = (state.stats.devices[id]?.total ?? 0) > 0
                        SidebarRow(title: state.deviceName(id), symbol: keys ? "keyboard" : "computermouse", detail: lastUsed(id), count: 0, warning: false)
                            .opacity(0.7)
                            .tag(SidebarItem.device(id))
                    }
                }
            }
            Section("Settings") {
                ForEach(SettingsPane.allCases) { pane in
                    Label(pane.title, systemImage: pane.symbol).tag(SidebarItem.settings(pane))
                }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            // Opaque backing: the list scrolls underneath the banner.
            Group {
                if state.simulated {
                    SimulationBanner(count: state.devices.count)
                } else if state.access != .granted && !state.settings.statsPaused {
                    PermissionBanner(state: state)
                } else if state.needsAttention {
                    StalledInputBanner()
                }
            }
            .padding(10)
            .background(.bar)
        }
    }

    var overviewDetail: String {
        if state.settings.statsPaused { return String(localized: "Counting paused") }
        let keys = String(localized: "\(state.todayTotal) keys"), clicks = String(localized: "\(state.todayClicks) clicks")
        return String(localized: "\(keys) · \(clicks) today", comment: "Two counts, e.g. “1,234 keys · 56 clicks today”")
    }

    func row(_ d: KeyboardDevice) -> some View {
        let s = state.stats.devices[d.id]
        let clicks = d.kind.isPointer
        return SidebarRow(title: state.deviceName(d.id), symbol: d.symbol,
                   detail: rowDetail(d),
                   count: clicks ? s?.pointer?.dailyClicks[KeyStats.dayKey(Date())] ?? 0 : s?.today() ?? 0,
                   clicks: clicks,
                   warning: (d.battery ?? 100) <= 15)
            .tag(SidebarItem.device(d.id))
            .contextMenu {
                ForEach(state.panes(for: d.id)) { pane in
                    Button("Show \(pane.title)") { state.show(d.id, pane) }
                }
            }
    }

    func rowDetail(_ d: KeyboardDevice) -> String {
        if !state.isCounted(d.id) { return String(localized: "\(d.kind.title) · not counted") }
        var parts = [d.transport.title]
        if let b = d.battery { parts.append(Format.percent(Double(b) / 100)) }
        if let p = state.profiles[d.id]?.index { parts.append(state.profileName(d.id, p)) }
        return parts.joined(separator: " · ")
    }

    func lastUsed(_ id: String) -> String {
        let s = state.stats.devices[id]
        let days = Array((s?.daily ?? [:]).filter { $0.value > 0 }.keys) + Array((s?.pointer?.dailyClicks ?? [:]).filter { $0.value > 0 }.keys)
        guard let last = days.max() else { return "" }
        return String(localized: "Last used \(StatsContent.prettyDay(last))")
    }
}

struct SidebarRow: View {
    let title: String
    let symbol: String
    let detail: String
    let count: Int
    var clicks = false
    var warning = false

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).lineLimit(1).truncationMode(Text.TruncationMode.forDeviceName(title)).help(title)
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(warning ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary)).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if count > 0 {
                Label(count.formatted(.number.notation(.compactName)), systemImage: clicks ? "cursorarrow.click" : "keyboard")
                    .labelStyle(TrailingIconLabelStyle())
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    .help(clicks ? Text("Clicks today") : Text("Presses today"))
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Device page

struct DevicePage: View {
    let id: String
    @Bindable var state: AppState

    var device: KeyboardDevice? { state.devices.first { $0.id == id } }

    var body: some View {
        let stats = state.stats.devices[id] ?? DeviceStats()
        Group {
            switch state.pane(for: id) {
            case .typing:
                page { StatsContent(deviceID: id, stats: stats, state: state) }
            case .pointing:
                page { PointerStatsContent(deviceID: id, stats: stats, state: state, kind: device?.kind ?? .mouse) }
            case .setup:
                SetupForm(id: id, device: device, state: state)
            }
        }
        .navigationTitle(state.deviceName(id))
        .navigationSubtitle(subtitle)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: Binding(get: { state.pane(for: id) }, set: { state.windowPane = $0 })) {
                    ForEach(state.panes(for: id)) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
            }
        }
    }

    func page<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        ScrollView {
            content().padding(20).frame(maxWidth: 1000).frame(maxWidth: .infinity)
        }
    }

    var subtitle: String {
        guard let d = device else { return String(localized: "Not connected") }
        var parts = [d.transport.title]
        if let b = d.battery { parts.append(String(localized: "\(Format.percent(Double(b) / 100)) battery")) }
        if let p = state.profiles[d.id]?.index { parts.append(state.profileName(d.id, p)) }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Setup

struct SetupForm: View {
    let id: String
    let device: KeyboardDevice?
    @Bindable var state: AppState
    @State private var confirmReset = false

    var stats: DeviceStats { state.stats.devices[id] ?? DeviceStats() }

    var body: some View {
        Form {
            Section {
                TextField("Name", text: Binding(get: { state.settings.customNames[id] ?? "" },
                                                set: { state.setCustomName(id, $0) }),
                          prompt: Text(state.originalName(id)))
                Toggle(countingTitle, isOn: Binding(get: { state.isCounted(id) }, set: { state.setCounted(id, $0) }))
            } footer: {
                Text(countingNote)
            }

            if let d = device, d.capabilities.contains(.wootingProfiles) {
                Section {
                    LabeledContent("Active profile") { ProfilePicker(device: d, state: state) }
                    if case .failed(let msg) = state.profiles[d.id] {
                        Label(msg, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
                    }
                    ForEach(0..<WootingProtocol.profileCount, id: \.self) { i in
                        TextField("Profile \(i + 1) name", text: Binding(
                            get: { state.settings.profileNames[d.id]?[safe: i] ?? "" },
                            set: { state.setProfileName(d.id, i, $0) }), prompt: Text("Add a name"))
                    }
                } header: {
                    Text("Wooting profiles")
                } footer: {
                    Text("Names are shown in the menu bar and in statistics. They stay on this Mac.")
                }
                Section {
                    RulesEditor(device: d, state: state)
                } header: {
                    Text("Switch profile automatically")
                } footer: {
                    Text("Switch to the active app, then use “Add” to give it the current profile.")
                }
            }

            if let d = device, d.transport != .builtIn, d.kind == .keyboard {
                Section {
                    RemapToggles(device: d, state: state, checkbox: false)
                } header: {
                    Text("Remap on this keyboard only")
                } footer: {
                    Text("Applies to every keyboard of this model. Uses macOS hidutil; removed when Keycord quits.")
                }
            }

            if device?.kind == .keyboard || (state.stats.devices[id]?.total ?? 0) > 0 {
                Section {
                    Picker("Key layout", selection: Binding(
                        get: { state.settings.heatmapLayouts[id] }, set: { state.setHeatmapLayout($0, for: id) })) {
                        Text("Automatic (\(state.heatmapLayout(for: id).title))").tag(PhysicalLayout?.none)
                        Divider()
                        ForEach(PhysicalLayout.allCases) { Text($0.title).tag(PhysicalLayout?.some($0)) }
                    }
                } header: {
                    Text("Heatmap")
                } footer: {
                    Text("The shape of the keys: ANSI (US, a wide Return), ISO (most of Europe: a tall Return and a key left of Z) or JIS (Japan). Automatic goes by keys only one shape has.")
                }
            }

            Section("Device") {
                if let d = device {
                    LabeledContent("Type", value: d.kind.title)
                    LabeledContent("Brand", value: d.brand)
                    LabeledContent("Connection", value: d.transport.title)
                    if let since = state.connectedSince[d.id] {
                        LabeledContent("Connected") { Text(since, format: .relative(presentation: .named)) }
                    }
                    LabeledContent("Vendor : Product") { Text(d.vidpid).monospaced().textSelection(.enabled) }
                    if let f = d.firmwareString { LabeledContent("Firmware") { Text(f).monospaced() } }
                    if let b = d.battery { LabeledContent("Battery", value: Format.percent(Double(b) / 100)) }
                    if let via = state.viaInfo[d.id] {
                        LabeledContent("VIA protocol", value: String(format: "%X", via.protocolVersion))
                        if let l = via.layers { LabeledContent("Layers", value: l.formatted()) }
                        if let u = via.uptime {
                            LabeledContent("Uptime", value: Duration.seconds(u).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))
                        }
                    }
                    LabeledContent("HID interfaces", value: d.interfaces.count.formatted())
                } else {
                    LabeledContent("Status", value: "Not connected")
                    Text("Statistics are kept. Profiles and remaps come back when you plug it in.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Data") {
                if stats.total > 0 || device?.kind == .keyboard {
                    LabeledContent("Presses counted", value: stats.total.formatted())
                }
                if let p = stats.pointer, !p.isEmpty {
                    LabeledContent("Clicks counted", value: p.clicks.formatted())
                    LabeledContent("Cursor travel", value: PointerInsights.distance(meters: p.travelMM / 1000))
                }
                if let f = stats.firstSeen {
                    LabeledContent("Counting since", value: f.formatted(date: .abbreviated, time: .omitted))
                }
                LabeledContent("Export") {
                    Menu("Export…") {
                        if stats.total > 0 {
                            Button("Daily Key Counts (CSV)") { export(.daily) }
                            Button("Key Counts (CSV)") { export(.keys) }
                        }
                        if !(stats.pointer?.isEmpty ?? true) {
                            Button("Daily Clicks and Distances (CSV)") { export(.pointer) }
                        }
                        Button("All Statistics (JSON)") { export(.json) }
                    }
                    .fixedSize()
                    .disabled(!stats.hasActivity)
                }
                Button("Reset Counts…", role: .destructive) { confirmReset = true }
                    .disabled(!stats.hasActivity)
                    .confirmationDialog("Reset all counts for \(state.deviceName(id))?", isPresented: $confirmReset) {
                        Button("Reset", role: .destructive) { state.resetStats(for: id) }
                    } message: { Text("All statistics for this device are deleted. This can't be undone.") }
            }
        }
        .formStyle(.grouped)
    }

    var countingTitle: String {
        switch device?.kind {
        case .mouse?, .trackpad?: return String(localized: "Count clicks and movement")
        default: return String(localized: "Count key presses")
        }
    }

    var countingNote: String {
        switch device?.kind {
        case .securityKey?:
            return String(localized: "This looks like a security key. It types one-time passwords, so its presses are not counted unless you turn this on.")
        case .mouse?, .trackpad?:
            return String(localized: "Clicks, scrolling, cursor travel and gestures are counted. Key codes sent by its buttons count as key presses.")
        default:
            return String(localized: "The name is shown everywhere in Keycord. Turn counting off to leave this device out of statistics.")
        }
    }

    enum ExportKind { case daily, keys, pointer, json }

    /// Saves this keyboard's aggregates where the user picks. The files hold counts only.
    func export(_ kind: ExportKind) {
        let s = stats
        let (suffix, type, data): (String, UTType, Data) = switch kind {
        case .daily: ("daily", .commaSeparatedText, Data(StatsExport.dailyCSV(s).utf8))
        case .keys: ("keys", .commaSeparatedText, Data(StatsExport.keysCSV(s).utf8))
        case .pointer: ("clicks", .commaSeparatedText, Data(StatsExport.pointerDailyCSV(s.pointer ?? PointerStats()).utf8))
        case .json: ("statistics", .json, StatsExport.json(s))
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [type]
        let safeName = state.deviceName(id).replacingOccurrences(of: "/", with: "-")
        panel.nameFieldStringValue = "Keycord \(safeName) \(suffix).\(type.preferredFilenameExtension ?? "txt")"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do { try data.write(to: url, options: .atomic) } catch { NSSound.beep() }
        }
    }
}

// MARK: - Shared controls

struct ProfilePicker: View {
    let device: KeyboardDevice
    @Bindable var state: AppState

    var body: some View {
        let current = state.profiles[device.id]
        Picker("Profile", selection: Binding(
            get: { if case .switching(let t) = current { return t }; return current?.index ?? -1 },
            set: { state.switchProfile(device, to: $0) })) {
            ForEach(0..<WootingProtocol.profileCount, id: \.self) { i in
                Text(verbatim: (i + 1).formatted()).tag(i).help(state.profileName(device.id, i))
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .disabled({ if case .switching = current { return true }; return false }())
    }
}

struct RemapToggles: View {
    let device: KeyboardDevice
    @Bindable var state: AppState
    var checkbox = true

    var body: some View {
        ForEach(RemapPreset.allCases) { p in
            let toggle = Toggle(p.title, isOn: Binding(
                get: { state.remaps(for: device).contains(p) },
                set: { state.setRemap(p, on: $0, for: device) }))
            if checkbox { toggle.toggleStyle(.checkbox) } else { toggle }
        }
        if let active = state.remapActive[device.id], !state.remaps(for: device).isEmpty {
            Text(active.isEmpty ? String(localized: "macOS reports no active mapping") :
                    String(localized: "Active: \(active.map { "\(KeyNames.displayName($0.0))→\(KeyNames.displayName($0.1))" }.formatted(.list(type: .and)))"))
                .font(.caption).foregroundStyle(active.isEmpty ? .orange : .secondary)
        }
    }
}
