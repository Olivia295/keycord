import SwiftUI
import KeycordCore

/// The menu bar popover: which keyboards are connected and the quick controls for each.
/// Statistics and setup live in the Keycord window.
struct ContentView: View {
    @Bindable var state: AppState
    @Environment(\.openWindow) private var openWindow

    /// Opens the window on the selected device's page, or on the overview.
    func open(_ pane: DevicePane?) {
        if let pane, let id = state.selectedID {
            state.show(id, pane == .setup ? .setup : state.panes(for: id)[0])
        } else {
            state.windowSelection = .overview
        }
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .padding(.bottom, 10)

            if state.simulated {
                SimulationBanner(count: state.devices.count)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            } else if state.access != .granted && !state.settings.statsPaused {
                PermissionBanner(state: state)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            } else if state.needsAttention {
                StalledInputBanner()
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }
            ForEach(state.lowBatteryDevices) { d in
                LowBatteryBanner(name: state.deviceName(d.id), level: d.battery ?? 0)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 8)
            }

            Divider()

            if state.devices.isEmpty {
                ContentUnavailableView("No keyboard connected", systemImage: "keyboard",
                                       description: Text("Plug in a keyboard or mouse, or connect one over Bluetooth."))
                    .frame(height: 160)
            } else {
                // A desk with many keyboards scrolls instead of growing past the screen.
                if !state.settings.menuShowDevices {
                    EmptyView()
                } else if state.devices.count > 6 {
                    ScrollView { deviceList }.frame(height: 6 * 50)
                } else {
                    deviceList
                }

                if state.settings.menuShowControls,
                   let d = state.devices.first(where: { $0.id == state.selectedID }), QuickControls.hasControls(d) {
                    Divider()
                    QuickControls(device: d, state: state, openSetup: { open(.setup) })
                        .padding(14)
                        .id(d.id)
                }
            }

            Divider()
            HStack {
                Button { open(nil) } label: {
                    Label("Open Keycord", systemImage: "chart.bar.xaxis")
                        .frame(maxWidth: .infinity)
                }
                .keyboardShortcut("o")
                .controlSize(.large)
            }
            .padding(10)
        }
        .frame(width: 340)
        .onAppear {
            state.refreshAccess(startIfGranted: true)
            state.refreshProfiles()
        }
    }

    private var deviceList: some View {
        VStack(spacing: 2) {
            ForEach(state.devices) { d in
                DeviceRow(device: d, state: state, selected: state.selectedID == d.id)
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy(duration: 0.2)) { state.selectedID = d.id } }
            }
        }
        .padding(6)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Keycord").font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Menu {
                Toggle("Pause Counting", isOn: Binding(get: { state.settings.statsPaused }, set: { state.setStatsPaused($0) }))
                if !state.settings.statsPaused {
                    Button("Pause for 1 Hour") { state.setStatsPaused(true, until: Date().addingTimeInterval(3600)) }
                    Button("Pause Until Tomorrow") { state.setStatsPaused(true, until: Self.tomorrow) }
                }
                if let app = state.lastApp, state.exclusionLevel(app.bundleID) == nil {
                    Button("Don’t Count in \(app.name)") { state.addExcludedApp(bundleID: app.bundleID, name: app.name) }
                }
                Toggle("Launch at Login", isOn: Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
                Divider()
                Button("Overview…") { open(nil) }
                Button("Statistics…") { open(.typing) }
                Button("Setup…") { open(.setup) }.keyboardShortcut(",")
                Divider()
                Button("Quit Keycord") { NSApp.terminate(nil) }.keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis.circle").imageScale(.large)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel("More")
        }
    }

    /// When the next day starts (midnight, or the hour set in Settings).
    static var tomorrow: Date {
        let cal = Calendar.current
        let start = cal.date(byAdding: .day, value: 1, to: KeyStats.calendarDay())!
        return cal.date(byAdding: .hour, value: KeyStats.dayStartHour, to: start)!
    }

    private var subtitle: String {
        if state.settings.statsPaused, let until = state.settings.pausedUntil {
            return String(localized: "Counting paused until \(until.formatted(date: .omitted, time: .shortened))")
        }
        if state.settings.statsPaused { return String(localized: "Counting paused") }
        if let m = state.minutesToBreak {
            return String(localized: "\(today) · break in \(m) min", comment: "Today's counts, then minutes until the break reminder")
        }
        return today
    }

    private var today: String {
        guard !state.pointerDevices.isEmpty || state.todayClicks > 0 else {
            return String(localized: "\(state.todayTotal) keys today")
        }
        let keys = String(localized: "\(state.todayTotal) keys"), clicks = String(localized: "\(state.todayClicks) clicks")
        return String(localized: "\(keys) · \(clicks) today", comment: "Two counts, e.g. “1,234 keys · 56 clicks today”")
    }
}

/// Input Monitoring is allowed, the devices are in use, yet no input reaches Keycord, even after
/// it reopened its listeners.
struct StalledInputBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Keycord isn’t receiving input").font(.callout.weight(.medium))
                Text("macOS moves the cursor but no longer passes the devices’ input to Keycord, so nothing is counted. Quit and reopen Keycord. If that doesn’t help, remove Keycord from Input Monitoring with −, then open it again.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Open System Settings…") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct PermissionBanner: View {
    let state: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 4) {
                Text("Counting needs Input Monitoring").font(.callout.weight(.medium))
                Text("Keycord stores only how often keys and buttons are pressed, never what you type.")
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if state.access == .denied {
                    // The grant belongs to one code signature; a rebuilt or re-signed copy is denied
                    // while the switch in System Settings still shows as on.
                    Text("Already switched on there? Then this copy of Keycord is signed differently, for example after a new build. Remove Keycord from the list with −, then open it again.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button(state.access == .unknown ? "Allow…" : "Open System Settings…") { state.requestAccess() }
                    .controlSize(.small)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct SimulationBanner: View {
    let count: Int
    var body: some View {
        Label {
            Text("Simulation: \(count) sample devices. Nothing is saved and no keyboard is changed.")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "testtube.2")
        }
        .font(.caption)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.purple.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct LowBatteryBanner: View {
    let name: String
    let level: Int
    var body: some View {
        Label {
            Text("\(name) is at \(Format.percent(Double(level) / 100)). Charge it soon.").fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "battery.25").foregroundStyle(.red)
        }
        .font(.caption)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

struct DeviceRow: View {
    let device: KeyboardDevice
    let state: AppState
    let selected: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: device.symbol)
                .font(.title3)
                .frame(width: 26)
                .foregroundStyle(selected ? Color.accentColor : .secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.deviceName(device.id)).font(.callout.weight(.medium)).lineLimit(1)
                    .truncationMode(Text.TruncationMode.forDeviceName(state.deviceName(device.id))).help(state.deviceName(device.id))
                HStack(spacing: 6) {
                    Label(device.transport.title, systemImage: device.transport.symbol)
                    if !state.isCounted(device.id) { Text("Not counted") }
                    if let b = device.battery { BatteryLabel(level: b) }
                    if let p = state.profiles[device.id] { ProfileBadge(state: p, name: { state.profileName(device.id, $0) }) }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .labelStyle(.titleAndIcon)
            }
            Spacer(minLength: 4)
            TodayCounts(keys: state.stats.devices[device.id]?.today() ?? 0,
                        clicks: state.stats.devices[device.id]?.pointer?.dailyClicks[KeyStats.dayKey(Date())] ?? 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .opacity(device.kind == .securityKey ? 0.7 : 1)
        .background(selected ? Color.accentColor.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Today's keys and clicks for one device, each marked with its symbol.
struct TodayCounts: View {
    let keys: Int
    let clicks: Int
    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if keys > 0 { Label(keys.formatted(), systemImage: "keyboard").help("Key presses today") }
            if clicks > 0 { Label(clicks.formatted(), systemImage: "cursorarrow.click").help("Clicks today") }
        }
        .labelStyle(TrailingIconLabelStyle())
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
    }
}

struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 3) {
            configuration.title
            configuration.icon.imageScale(.small)
        }
    }
}

struct BatteryLabel: View {
    let level: Int
    var body: some View {
        let symbol = level > 87 ? "battery.100" : level > 62 ? "battery.75" : level > 37 ? "battery.50" : level > 12 ? "battery.25" : "battery.0"
        Label { Text(verbatim: Format.percent(Double(level) / 100)) } icon: { Image(systemName: symbol) }
            .foregroundStyle(level <= 15 ? .red : .secondary)
    }
}

struct ProfileBadge: View {
    let state: ProfileState
    let name: (Int) -> String
    var body: some View {
        switch state {
        case .active(let i): Label(name(i), systemImage: "square.stack.3d.up")
        case .switching: Label("Switching…", systemImage: "arrow.triangle.2.circlepath")
        case .failed: Label("Profile unavailable", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .unknown: EmptyView()
        }
    }
}

// MARK: - Quick controls

/// Only what you change often: the Wooting profile and the remap switches.
struct QuickControls: View {
    let device: KeyboardDevice
    @Bindable var state: AppState
    var openSetup: () -> Void = {}

    static func hasControls(_ d: KeyboardDevice) -> Bool {
        d.capabilities.contains(.wootingProfiles) || (d.transport != .builtIn && d.kind == .keyboard)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if device.capabilities.contains(.wootingProfiles) {
                MenuSection(title: "Profile") {
                    HStack {
                        ProfilePicker(device: device, state: state)
                        Spacer()
                        if let i = state.profiles[device.id]?.index, state.settings.profileNames[device.id]?[safe: i]?.isEmpty == false {
                            Text(state.profileName(device.id, i)).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    if case .failed(let msg) = state.profiles[device.id] {
                        Label(msg, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                    Button(action: openSetup) {
                        let n = state.rules(for: device.id).rules.count
                        n == 0 ? Text("Switch automatically by app…") : Text("Switches automatically in \(n) apps…")
                    }
                    .buttonStyle(.link)
                    .font(.caption)
                }
            }
            if device.transport != .builtIn && device.kind == .keyboard {
                MenuSection(title: "Remap this keyboard") {
                    RemapToggles(device: device, state: state)
                }
            }
        }
    }
}

struct MenuSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
            content
        }
    }
}

struct RulesEditor: View {
    let device: KeyboardDevice
    @Bindable var state: AppState

    var body: some View {
        let rules = state.rules(for: device.id)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(rules.rules) { rule in
                HStack {
                    Text(rule.appName).lineLimit(1)
                    Spacer()
                    Picker("Profile", selection: Binding(get: { rule.profile }, set: { newValue in
                        var r = rules
                        if let i = r.rules.firstIndex(of: rule) { r.rules[i].profile = newValue }
                        state.setRules(r, for: device.id)
                    })) {
                        ForEach(0..<WootingProtocol.profileCount, id: \.self) { Text("Profile \($0 + 1)").tag($0) }
                    }
                    .labelsHidden().fixedSize()
                    Button {
                        var r = rules
                        r.rules.removeAll { $0 == rule }
                        state.setRules(r, for: device.id)
                    } label: { Image(systemName: "minus.circle") }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Remove \(rule.appName)")
                }
                .font(.callout)
            }

            if let app = state.lastApp, !rules.rules.contains(where: { $0.bundleID == app.bundleID }) {
                Button {
                    var r = rules
                    r.rules.append(ProfileRule(bundleID: app.bundleID, appName: app.name, profile: state.profiles[device.id]?.index ?? 0))
                    state.setRules(r, for: device.id)
                } label: { Label("Add \(app.name) with current profile", systemImage: "plus.circle") }
                .buttonStyle(.borderless)
                .font(.callout)
            }

            HStack {
                Text("Other apps").font(.callout)
                Spacer()
                Picker("Other apps", selection: Binding(get: { rules.fallback ?? -1 }, set: { v in
                    var r = rules
                    r.fallback = v < 0 ? nil : v
                    state.setRules(r, for: device.id)
                })) {
                    Text("Keep current").tag(-1)
                    ForEach(0..<WootingProtocol.profileCount, id: \.self) { Text("Profile \($0 + 1)").tag($0) }
                }
                .labelsHidden().fixedSize()
            }
        }
        .padding(.top, 4)
    }
}

