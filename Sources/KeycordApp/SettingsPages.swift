import SwiftUI
import UniformTypeIdentifiers
import KeycordCore

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, menuBar, privacy, notifications, data
    var id: Self { self }
    var title: LocalizedStringKey {
        switch self {
        case .general: "General"
        case .menuBar: "Menu Bar"
        case .privacy: "Privacy"
        case .notifications: "Notifications"
        case .data: "Data"
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .menuBar: "menubar.rectangle"
        case .privacy: "hand.raised"
        case .notifications: "bell.badge"
        case .data: "externaldrive"
        }
    }
}

struct SettingsPage: View {
    let pane: SettingsPane
    @Bindable var state: AppState

    var body: some View {
        Group {
            switch pane {
            case .general: GeneralSettings(state: state)
            case .menuBar: MenuBarSettings(state: state)
            case .privacy: PrivacySettings(state: state)
            case .notifications: NotificationSettings(state: state)
            case .data: DataSettings(state: state)
            }
        }
        .formStyle(.grouped)
        .navigationTitle(pane.title)
        .navigationSubtitle("")
    }
}

// MARK: - General

struct GeneralSettings: View {
    @Bindable var state: AppState
    @State private var language = AppLanguage.chosen ?? ""

    var body: some View {
        Form {
            Section {
                Picker("Language", selection: $language) {
                    Text("System (\(AppLanguage.endonym(Locale.preferredLanguages.first ?? "en")))").tag("")
                    Divider()
                    ForEach(AppLanguage.available, id: \.self) { code in
                        Text(verbatim: AppLanguage.endonym(code)).tag(code)
                    }
                }
                .onChange(of: language) { _, new in AppLanguage.chosen = new.isEmpty ? nil : new }
                if needsRelaunch {
                    LabeledContent {
                        Button("Relaunch Keycord") { AppLanguage.relaunch() }
                    } label: {
                        Text("The new language is used after Keycord restarts.").foregroundStyle(.secondary)
                    }
                }
                Picker("Units", selection: Binding(get: { state.settings.units }, set: { state.setUnits($0) })) {
                    Text("System (\(Locale.current.measurementSystem == .us ? String(localized: "Imperial") : String(localized: "Metric")))")
                        .tag(UnitSystem.system)
                    Text("Metric (m, km)").tag(UnitSystem.metric)
                    Text("Imperial (ft, mi)").tag(UnitSystem.imperial)
                }
                Toggle("Launch at login", isOn: Binding(get: { state.launchAtLogin }, set: { state.setLaunchAtLogin($0) }))
            }
            Section {
                Toggle("Pause counting", isOn: Binding(get: { state.settings.statsPaused }, set: { state.setStatsPaused($0) }))
                Toggle("Count mouse and trackpad", isOn: Binding(get: { state.settings.pointerTracking }, set: { state.setPointerTracking($0) }))
            } header: {
                Text("Counting")
            } footer: {
                Text("Mouse and trackpad: clicks per button, scrolling, cursor travel on screen and trackpad gestures. Each is credited to the device macOS says sent it.")
            }
            Section {
                LabeledContent("Input Monitoring") {
                    if state.access == .granted {
                        Label("Allowed", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button(state.access == .unknown ? "Allow…" : "Open System Settings…") { state.requestAccess() }
                    }
                }
            } header: {
                Text("Permission")
            } footer: {
                Text("Needed only for counting keys, clicks and gestures. Detecting devices, switching profiles and remapping work without it.")
            }
        }
    }

    var needsRelaunch: Bool {
        let target = language.isEmpty ? Bundle.preferredLocalizations(from: Bundle.main.localizations,
                                                                       forPreferences: Locale.preferredLanguages).first : language
        return target != nil && target != AppLanguage.current
    }
}

// MARK: - Menu bar

struct MenuBarSettings: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section {
                LabeledContent("Preview") {
                    MenuBarLabelContent(state: state)
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(.quaternary, in: RoundedRectangle(cornerRadius: 5))
                }
                Picker("Show", selection: Binding(get: { state.settings.menuBarContent }, set: { state.setMenuBarContent($0) })) {
                    ForEach(MenuBarContent.allCases) { Text($0.title).tag($0) }
                }
                Picker("Icon", selection: Binding(get: { state.settings.menuBarSymbol }, set: { state.setMenuBarSymbol($0) })) {
                    ForEach(MenuBarSymbol.allCases) { s in
                        Label(s.title, systemImage: s.systemName).tag(s)
                    }
                }
                Toggle("Show battery level when a device runs low", isOn: Binding(
                    get: { state.settings.menuBarBattery }, set: { state.setMenuBarBattery($0) }))
            } footer: {
                Text("Counts are today’s, for all counted devices, shortened as they grow (12K). With “Icon only”, a Wooting keyboard’s active profile number is shown next to the icon.")
            }
        }
    }
}

// MARK: - Privacy

struct PrivacySettings: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section {
                Toggle("Don’t count while Secure Input is on", isOn: Binding(
                    get: { state.settings.skipSecureInput }, set: { state.setSkipSecureInput($0) }))
            } footer: {
                Text("macOS turns on Secure Input while you type a password, and in apps such as Terminal when Secure Keyboard Entry is on. Presses made then are left out completely.")
            }
            Section {
                if state.settings.excludedApps.isEmpty {
                    Text("No apps excluded.").foregroundStyle(.secondary)
                }
                ForEach(state.settings.excludedApps) { app in
                    HStack {
                        AppIcon(bundleID: app.bundleID)
                        Text(app.name).lineLimit(1)
                        Spacer()
                        Picker("Exclusion", selection: Binding(get: { app.level }, set: { state.setExclusionLevel($0, for: app.bundleID) })) {
                            ForEach(ExclusionLevel.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden().fixedSize()
                        Button { state.removeExcludedApp(app.bundleID) } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text("Remove \(app.name)"))
                    }
                }
                Menu("Add App…") {
                    ForEach(state.excludableApps, id: \.bundleID) { app in
                        Button(app.name) { state.addExcludedApp(bundleID: app.bundleID, name: app.name) }
                    }
                    if !state.excludableApps.isEmpty { Divider() }
                    Button("Choose from Applications…") { chooseApp() }
                }
                .fixedSize()
            } header: {
                Text("Excluded apps")
            } footer: {
                Text("“Count nothing” leaves out every press, click and movement while the app is in front. “Count, without app or shortcuts” keeps the totals but not which app or which shortcut.")
            }
            Section {
                Text("Keycord stores how often each key is pressed and each button is clicked, how far the cursor and pages move, and clicks on a coarse 32 × 20 grid of each display. Never the order of keys, any text, or the cursor’s path. Nothing leaves this Mac.")
                    .foregroundStyle(.secondary)
            } header: {
                Text("What is stored")
            }
        }
    }

    func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        panel.begin { response in
            guard response == .OK else { return }
            for url in panel.urls {
                guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { continue }
                let name = FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
                state.addExcludedApp(bundleID: id, name: name)
            }
        }
    }
}

struct AppIcon: View {
    let bundleID: String
    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 18, height: 18)
        } else {
            Image(systemName: "app.dashed").frame(width: 18, height: 18)
        }
    }
}

// MARK: - Notifications

struct NotificationSettings: View {
    @Bindable var state: AppState

    var body: some View {
        Form {
            Section {
                Toggle("Low battery alerts", isOn: Binding(get: { state.settings.lowBatteryAlerts }, set: { state.setLowBatteryAlerts($0) }))
                Picker("Alert at", selection: Binding(get: { state.settings.batteryThreshold }, set: { state.setBatteryThreshold($0) })) {
                    ForEach([5, 10, 15, 20, 25, 30], id: \.self) { Text(verbatim: Format.percent(Double($0) / 100)).tag($0) }
                }
                .disabled(!state.settings.lowBatteryAlerts)
            } header: {
                Text("Battery")
            } footer: {
                Text("One alert when a wireless keyboard or mouse drops to this level, and again only after it has been charged.")
            }
            Section {
                Picker("Remind me", selection: Binding(get: { state.settings.breakMinutes }, set: { state.setBreakMinutes($0) })) {
                    Text("Never").tag(0)
                    ForEach([30, 45, 60, 90], id: \.self) { Text("After \($0) minutes").tag($0) }
                }
            } header: {
                Text("Breaks")
            } footer: {
                Text("Counts minutes of typing and clicking. A pause of 5 minutes or more starts the count again.")
            }
        }
    }
}

// MARK: - Data

struct DataSettings: View {
    @Bindable var state: AppState
    @State private var confirmReset = false
    @State private var pendingRestore: Data?
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                LabeledContent("Data folder") {
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([Storage.directory]) }
                }
                LabeledContent("Backup") {
                    HStack {
                        Button("Back Up…") { backUp() }
                        Button("Restore…") { chooseRestore() }
                    }
                }
            } footer: {
                Text("A backup is one file with every statistic and setting, for keeping a copy or moving to another Mac.")
            }
            Section {
                Button("Reset All Statistics…", role: .destructive) { confirmReset = true }
            } footer: {
                Text("Per-device resets are on each device’s Setup page.")
            }
            Section {
                LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev")
            }
        }
        .confirmationDialog("Reset all statistics?", isPresented: $confirmReset) {
            Button("Reset All", role: .destructive) { state.resetAllStats() }
        } message: {
            Text("Counts for every device are deleted. Settings stay. This can’t be undone, unless you have a backup.")
        }
        .confirmationDialog("Replace everything with this backup?", isPresented: Binding(
            get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("Replace", role: .destructive) {
                if let data = pendingRestore {
                    do { try state.restore(from: data) } catch { problem = String(localized: "This file is not a Keycord backup.") }
                }
                pendingRestore = nil
            }
        } message: {
            Text("Current statistics and settings are replaced by the ones in the file.")
        }
        .alert("Can’t restore", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") { problem = nil }
        } message: { Text(problem ?? "") }
    }

    func backUp() {
        guard let data = try? state.backupData() else { NSSound.beep(); return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "Keycord Backup \(Date().formatted(.iso8601.year().month().day())).json"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do { try data.write(to: url, options: .atomic) } catch { NSSound.beep() }
        }
    }

    func chooseRestore() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            guard let data = try? Data(contentsOf: url) else { problem = String(localized: "The file can’t be read."); return }
            pendingRestore = data
        }
    }
}
