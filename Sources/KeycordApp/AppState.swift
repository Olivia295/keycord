import AppKit
import Carbon
import Observation
import ServiceManagement
import UserNotifications
import KeycordCore

struct Settings: Codable, Equatable {
    /// "vvvv:pppp" -> presets. Keyed by model: hidutil matches on VendorID/ProductID.
    var remaps: [String: Set<RemapPreset>] = [:]
    /// Wooting device id -> rules
    var profileRules: [String: ProfileRules] = [:]
    /// Wooting device id -> custom names for profiles 0...3
    var profileNames: [String: [String]] = [:]
    var statsPaused = false
    /// Device id -> last known name, so keyboards that are unplugged still show by name in stats.
    var deviceNames: [String: String] = [:]
    /// Device id -> name the user gave it.
    var customNames: [String: String] = [:]
    /// Device id -> count presses or not, where the user changed the default for its kind.
    var countingOverrides: [String: Bool] = [:]
    var lowBatteryAlerts = true
    /// Count clicks, scrolling and cursor travel from mice and trackpads.
    var pointerTracking = true
    var menuBarContent: MenuBarContent = .icon
    var menuBarSymbol: MenuBarSymbol = .keyboard
    /// Show the battery level of a device that is running low next to the menu bar icon.
    var menuBarBattery = true
    var units: UnitSystem = .system
    var excludedApps: [ExcludedApp] = []
    /// Skip presses while macOS Secure Input is on (password fields, Terminal's Secure Keyboard Entry).
    var skipSecureInput = true
    var batteryThreshold = 15
    /// Remind to take a break after this many minutes of activity without a pause; 0 is off.
    var breakMinutes = 0
    var welcomeDone = false
    /// Show Keycord in the Dock and the app switcher, not only in the menu bar.
    var showInDock = false
    var openHotkey: HotkeyChoice = .off
    var pauseHotkey: HotkeyChoice = .off
    /// Counting resumes by itself at this moment; nil while paused until turned back on.
    var pausedUntil: Date?
    /// 0–6: presses before this hour count toward the day before.
    var dayStartHour = 0
    /// One notification a day when today's key presses pass this; 0 is off.
    var dailyKeyLimit = 0
    /// A pause this long counts as a break and starts the reminder's count again.
    var breakIdleMinutes = 5
    /// Hold the break reminder while a full-screen app is in front or a call is on.
    var breakHoldWhenBusy = true
    /// Heatmap key shape per device id; missing means automatic.
    var heatmapLayouts: [String: PhysicalLayout] = [:]
    /// What the menu shows below its header.
    var menuShowDevices = true
    var menuShowControls = true

    init() {}

    // Every field optional on load: adding a setting must never wipe the user's existing ones.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        remaps = try c.decodeIfPresent([String: Set<RemapPreset>].self, forKey: .remaps) ?? [:]
        profileRules = try c.decodeIfPresent([String: ProfileRules].self, forKey: .profileRules) ?? [:]
        profileNames = try c.decodeIfPresent([String: [String]].self, forKey: .profileNames) ?? [:]
        statsPaused = try c.decodeIfPresent(Bool.self, forKey: .statsPaused) ?? false
        deviceNames = try c.decodeIfPresent([String: String].self, forKey: .deviceNames) ?? [:]
        customNames = try c.decodeIfPresent([String: String].self, forKey: .customNames) ?? [:]
        countingOverrides = try c.decodeIfPresent([String: Bool].self, forKey: .countingOverrides) ?? [:]
        lowBatteryAlerts = try c.decodeIfPresent(Bool.self, forKey: .lowBatteryAlerts) ?? true
        pointerTracking = try c.decodeIfPresent(Bool.self, forKey: .pointerTracking) ?? true
        menuBarContent = (try? c.decodeIfPresent(MenuBarContent.self, forKey: .menuBarContent)) ?? .icon
        menuBarSymbol = (try? c.decodeIfPresent(MenuBarSymbol.self, forKey: .menuBarSymbol)) ?? .keyboard
        menuBarBattery = try c.decodeIfPresent(Bool.self, forKey: .menuBarBattery) ?? true
        units = (try? c.decodeIfPresent(UnitSystem.self, forKey: .units)) ?? .system
        excludedApps = (try? c.decodeIfPresent([ExcludedApp].self, forKey: .excludedApps)) ?? []
        skipSecureInput = try c.decodeIfPresent(Bool.self, forKey: .skipSecureInput) ?? true
        batteryThreshold = try c.decodeIfPresent(Int.self, forKey: .batteryThreshold) ?? 15
        breakMinutes = try c.decodeIfPresent(Int.self, forKey: .breakMinutes) ?? 0
        // Someone who already used Keycord has seen what it does; only new installs get the welcome.
        welcomeDone = try c.decodeIfPresent(Bool.self, forKey: .welcomeDone) ?? true
        showInDock = try c.decodeIfPresent(Bool.self, forKey: .showInDock) ?? false
        openHotkey = (try? c.decodeIfPresent(HotkeyChoice.self, forKey: .openHotkey)) ?? .off
        pauseHotkey = (try? c.decodeIfPresent(HotkeyChoice.self, forKey: .pauseHotkey)) ?? .off
        pausedUntil = try? c.decodeIfPresent(Date.self, forKey: .pausedUntil)
        dayStartHour = min(max(try c.decodeIfPresent(Int.self, forKey: .dayStartHour) ?? 0, 0), 6)
        dailyKeyLimit = try c.decodeIfPresent(Int.self, forKey: .dailyKeyLimit) ?? 0
        breakIdleMinutes = try c.decodeIfPresent(Int.self, forKey: .breakIdleMinutes) ?? 5
        breakHoldWhenBusy = try c.decodeIfPresent(Bool.self, forKey: .breakHoldWhenBusy) ?? true
        heatmapLayouts = (try? c.decodeIfPresent([String: PhysicalLayout].self, forKey: .heatmapLayouts)) ?? [:]
        menuShowDevices = try c.decodeIfPresent(Bool.self, forKey: .menuShowDevices) ?? true
        menuShowControls = try c.decodeIfPresent(Bool.self, forKey: .menuShowControls) ?? true
    }
}

enum ProfileState: Equatable {
    case unknown
    case switching(to: Int)
    case active(Int)
    case failed(String)

    var index: Int? {
        if case .active(let i) = self { return i }
        return nil
    }
}

@MainActor
@Observable
final class AppState {
    private(set) var devices: [KeyboardDevice] = []
    private(set) var stats = KeyStats()
    private(set) var settings = Settings()
    private(set) var access: InputMonitoringAccess = .unknown
    private(set) var profiles: [String: ProfileState] = [:]
    private(set) var viaInfo: [String: VIAInfo] = [:]
    private(set) var remapActive: [String: [(UInt16, UInt16)]] = [:]
    /// Last app in front other than Keycord, for "add rule for this app".
    private(set) var lastApp: (bundleID: String, name: String)?
    var selectedID: String?
    /// What the main window shows; the menu sets it before opening the window.
    var windowSelection: SidebarItem?
    var windowPane: DevicePane = .typing
    var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled
    /// HID input stopped arriving while the devices were in use, and restarting the listeners
    /// did not bring it back.
    private(set) var inputStalled = false
    /// Shortcuts another app already uses.
    private(set) var hotkeyTaken: Set<HotkeyAction> = []
    /// The main window is open; Keycord is in the Dock while it is.
    @ObservationIgnored var mainWindowOpen = false { didSet { applyDockPolicy() } }
    @ObservationIgnored private var watchdog = InputWatchdog()
    @ObservationIgnored private var stallRestartAt: TimeInterval?
    @ObservationIgnored private var limitNotifiedDay: String?
    /// A break reminder that waits for a full-screen app or a call to end.
    @ObservationIgnored private var breakHeld = false
    /// When each keyboard was connected (this session only).
    private(set) var connectedSince: [String: Date] = [:]
    /// `Keycord --simulate`: show `SimulatedDevices` with demo counts instead of real hardware.
    /// Nothing is read from or written to disk, and no device or hidutil call is made.
    let simulated = CommandLine.arguments.contains("--simulate")
    /// `--debug-pointer <file>`: append which device each pointer event is credited to.
    @ObservationIgnored private let debugLog: FileHandle? = {
        let a = CommandLine.arguments
        guard let i = a.firstIndex(of: "--debug-pointer"), i + 1 < a.count else { return nil }
        FileManager.default.createFile(atPath: a[i + 1], contents: nil)
        return FileHandle(forWritingAtPath: a[i + 1])
    }()
    private var debugPointer: Bool { debugLog != nil }
    private func debug(_ line: String) {
        debugLog?.write(Data(String(format: "%.3f %@\n", ProcessInfo.processInfo.systemUptime, line).utf8))
    }

    @ObservationIgnored private let monitor = DeviceMonitor()
    @ObservationIgnored private let capture = KeyCapture()
    @ObservationIgnored private var interfaceToDevice: [UInt64: String] = [:]
    @ObservationIgnored private var duplicateFilter = DuplicateFilter()
    @ObservationIgnored private var recorder = StatsRecorder()
    @ObservationIgnored private var analogMonitors: [String: AnalogMonitor] = [:]
    @ObservationIgnored private var frontApp: (bundleID: String, name: String)?
    @ObservationIgnored private var statsDirty = false
    @ObservationIgnored private let hidQueue = DispatchQueue(label: "keycord.hid", qos: .userInitiated)
    @ObservationIgnored private var timers: [Timer] = []
    @ObservationIgnored private var autoSwitchWork: DispatchWorkItem?
    @ObservationIgnored private var batteryWatch = BatteryWatch()
    @ObservationIgnored private lazy var pointerCapture = PointerCapture(allValues: debugPointer)
    @ObservationIgnored private let pointerMonitor = PointerMonitor()
    @ObservationIgnored private var pointerRecorder = PointerRecorder()
    @ObservationIgnored private var attribution = PointerAttribution()
    /// Screen events wait a moment for the HID activity that tells which device made them.
    @ObservationIgnored private var pendingPointer: [(action: PointerAction, time: TimeInterval, origin: PointerOrigin)] = []
    /// When the sender map was last rebuilt for an unknown sender, so a stray ID cannot cause a storm.
    @ObservationIgnored private var senderRebuildAt: TimeInterval = 0
    @ObservationIgnored private var pointerFlushScheduled = false
    /// Cursor travel and scrolling add up here and reach `stats` every few seconds, so the
    /// window is not redrawn for every pixel the cursor moves.
    @ObservationIgnored private var pendingDistance: [String: (travel: Double, scroll: Double)] = [:]
    @ObservationIgnored private var distanceCommitScheduled = false
    @ObservationIgnored private var breakTimer = BreakTimer()
    @ObservationIgnored private var layoutObserver: NSObjectProtocol?

    init() {
        layoutObserver = KeyboardLayoutLabels.startTracking()
        if simulated {
            settings.welcomeDone = true
            devicesChanged(SimulatedDevices.devices)
            // `--heatmap iso|jis`: draw every heatmap in that key shape, for screenshots.
            let a = CommandLine.arguments
            if let i = a.firstIndex(of: "--heatmap"), i + 1 < a.count, let layout = PhysicalLayout(rawValue: a[i + 1]) {
                for d in devices { settings.heatmapLayouts[d.id] = layout }
            }
            loadDemoStats()
            return
        }
        stats = Storage.load(KeyStats.self, from: "stats.json") ?? KeyStats()
        settings = Storage.load(Settings.self, from: "settings.json") ?? Settings()
        applyDisplaySettings()
        backUpIfDue()
        NotificationActions.shared.install()
        registerHotkeys()
        applyDockPolicy()

        monitor.onChange = { [weak self] devices in
            MainActor.assumeIsolated { self?.devicesChanged(devices) }
        }
        monitor.start()
        devicesChanged(monitor.devices)
        // A limit already passed today (Keycord restarted) is not announced again.
        if settings.dailyKeyLimit > 0, todayTotal >= settings.dailyKeyLimit { limitNotifiedDay = KeyStats.dayKey(Date()) }

        capture.onKey = { [weak self] iface, usage, down in
            MainActor.assumeIsolated { self?.key(interface: iface, usage: usage, down: down) }
        }
        pointerCapture.onActivity = { [weak self] iface, page in
            MainActor.assumeIsolated { self?.pointerActivity(interface: iface, page: page) }
        }
        pointerMonitor.onAction = { [weak self] action, time, origin in self?.pointerAction(action, at: time, origin: origin) }
        if debugPointer { pointerMonitor.onDebug = { [weak self] in self?.debug($0) } }
        refreshAccess(startIfGranted: true)

        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated { self?.appActivated(app) }
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.monitor.rebuild()
                // HID listeners can go quiet across sleep; open them again.
                self?.restartCapture()
                self?.reapplyAllRemaps()
                self?.refreshProfiles()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveStats(force: true)
                self?.clearRemapsOnQuit()
            }
        }
        if let front = NSWorkspace.shared.frontmostApplication { appActivated(front) }

        timers.append(Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.saveStats()
                self?.backUpIfDue()
            }
        })
        // The profile can also change from the keyboard's own profile key; check occasionally.
        let t = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                // Close typing bursts after a pause even if no further key comes.
                let before = self.stats
                self.recorder.flush(now: ProcessInfo.processInfo.systemUptime, into: &self.stats)
                if self.stats != before { self.statsDirty = true }
                self.refreshProfiles()
                // Pick up an Input Monitoring grant made in System Settings without a relaunch.
                if self.access != .granted { self.refreshAccess(startIfGranted: true) }
                if self.settings.statsPaused, let until = self.settings.pausedUntil, Date() >= until { self.setStatsPaused(false) }
                if self.breakHeld, !BusyState.isBusy() {
                    self.breakHeld = false
                    self.postBreakReminder()
                }
            }
        }
        t.tolerance = 5
        timers.append(t)
    }

    // MARK: Devices

    private func devicesChanged(_ new: [KeyboardDevice]) {
        let oldIDs = Set(devices.map(\.id))
        splitLaptopHistory(new)
        devices = new
        let now = Date()
        for d in new where connectedSince[d.id] == nil { connectedSince[d.id] = now }
        for id in oldIDs.subtracting(new.map(\.id)) { connectedSince[id] = nil }
        checkBatteries()
        interfaceToDevice = [:]
        for d in new { for i in d.interfaces { interfaceToDevice[i.registryID] = d.id } }
        rebuildSenders()
        if let sel = selectedID, !new.contains(where: { $0.id == sel }) { selectedID = nil }
        if selectedID == nil {
            selectedID = new.first(where: { $0.transport != .builtIn && $0.kind == .keyboard })?.id ?? new.first?.id
        }

        let unnamed = new.filter { settings.deviceNames[$0.id] != $0.name }
        if !unnamed.isEmpty {
            for d in unnamed { settings.deviceNames[d.id] = d.name }
            saveSettings()
        }
        for d in new where !oldIDs.contains(d.id) {
            applyRemap(for: d)
            if d.capabilities.contains(.wootingProfiles) { refreshProfile(d) }
            if d.capabilities.contains(.via) { loadVIA(d) }
        }
        for id in oldIDs.subtracting(new.map(\.id)) { profiles[id] = nil; viaInfo[id] = nil }
        syncAnalog()
    }

    /// The laptop's trackpad used to be counted with its keyboard. When it first appears on its
    /// own, its clicks, scrolling and travel move to it, and so does a counting switch set for both.
    private func splitLaptopHistory(_ new: [KeyboardDevice]) {
        for d in new {
            guard let combined = KeyboardDevice.combinedID(ofTrackpad: d.id) else { continue }
            if stats.movePointerStats(from: combined, to: d.id) {
                statsDirty = true
                saveStats(force: true)
            }
            if settings.countingOverrides[d.id] == nil, let on = settings.countingOverrides[combined] {
                settings.countingOverrides[d.id] = on
                saveSettings()
            }
        }
    }

    /// Devices Keycord has counted before but that are not connected now.
    var savedDeviceIDs: [String] {
        let connected = Set(devices.map(\.id))
        return stats.devices.filter { !connected.contains($0.key) && $0.value.hasActivity }
            .sorted { ($0.value.total, $0.value.pointer?.clicks ?? 0) > ($1.value.total, $1.value.pointer?.clicks ?? 0) }.map(\.key)
    }

    var wootingDevices: [KeyboardDevice] { devices.filter { $0.capabilities.contains(.wootingProfiles) } }
    /// Real keyboards, in the order the menu and sidebar list them.
    var keyboards: [KeyboardDevice] { devices.filter { $0.kind == .keyboard } }
    /// Mice and trackpads.
    var pointerDevices: [KeyboardDevice] { devices.filter { $0.kind.isPointer } }
    /// Security keys that report a keyboard interface.
    var otherDevices: [KeyboardDevice] { devices.filter { $0.kind == .securityKey } }

    /// Which pages a device has: typing for keyboards (or any device with key counts),
    /// pointing for mice, trackpads and laptops (or any device with clicks), setup always.
    func panes(for id: String) -> [DevicePane] {
        let d = devices.first { $0.id == id }
        let s = stats.devices[id]
        let typing = d?.kind == .keyboard || (s?.total ?? 0) > 0
        let pointing = d?.kind.isPointer == true || !(s?.pointer?.isEmpty ?? true)
        return (typing || !pointing ? [.typing] : []) + (pointing ? [.pointing] : []) + [.setup]
    }

    /// The page to show for a device: the one asked for if it has it, else its first.
    func pane(for id: String) -> DevicePane {
        let p = panes(for: id)
        return p.contains(windowPane) ? windowPane : p[0]
    }

    func show(_ id: String, _ pane: DevicePane) {
        windowSelection = .device(id)
        windowPane = pane
    }

    func isCounted(_ id: String) -> Bool {
        if let o = settings.countingOverrides[id] { return o }
        return devices.first(where: { $0.id == id })?.kind.countsByDefault ?? true
    }

    func setCounted(_ id: String, _ on: Bool) {
        let kindDefault = devices.first(where: { $0.id == id })?.kind.countsByDefault ?? true
        settings.countingOverrides[id] = on == kindDefault ? nil : on
        saveSettings()
    }

    // MARK: Battery

    var lowBatteryDevices: [KeyboardDevice] {
        devices.filter { ($0.battery ?? 100) <= batteryWatch.threshold }
    }

    private func checkBatteries() {
        let levels = Dictionary(devices.compactMap { d in d.battery.map { (d.id, $0) } }, uniquingKeysWith: { a, _ in a })
        let fresh = batteryWatch.check(levels)
        guard settings.lowBatteryAlerts, !fresh.isEmpty else { return }
        for d in fresh.compactMap({ id in devices.first { $0.id == id } }) {
            let level = Format.percent(Double(d.battery ?? 0) / 100)
            notify(id: "battery-\(d.id)", title: String(localized: "\(deviceName(d.id)) battery is low"),
                   body: String(localized: "\(level) left. Charge it soon so it does not disconnect."))
        }
    }

    func setLowBatteryAlerts(_ on: Bool) {
        settings.lowBatteryAlerts = on
        saveSettings()
    }

    // MARK: Key stats

    /// Counting is on but macOS gives Keycord no input: never granted, switched off, or granted to
    /// a copy signed differently (System Settings then still shows Keycord as switched on).
    var countingBlocked: Bool { !simulated && access != .granted && !settings.statsPaused }

    /// Something keeps Keycord from counting that the user should know about.
    var needsAttention: Bool { countingBlocked || (inputStalled && !settings.statsPaused) }

    func refreshAccess(startIfGranted: Bool = false) {
        guard !simulated else { return }
        access = InputMonitoringAccess.current
        if access == .granted, startIfGranted, !settings.statsPaused { capture.start() }
        syncPointer()
        syncAnalog()
    }

    func requestAccess() {
        if InputMonitoringAccess.current == .unknown {
            InputMonitoringAccess.request()
        } else if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
            NSWorkspace.shared.open(url)
        }
        refreshAccess(startIfGranted: true)
    }

    private func key(interface: UInt64, usage: UInt16, down: Bool) {
        guard !settings.statsPaused else { return }
        if interfaceToDevice[interface] == nil { monitor.rebuild() }
        guard let device = interfaceToDevice[interface], isCounted(device) else { return }
        let exclusion = exclusionLevel(frontApp?.bundleID)
        guard exclusion != .everything else { return }
        // A key-up must still reach the recorder so a held modifier is released.
        if down, settings.skipSecureInput, IsSecureEventInputEnabled() { return }
        let now = ProcessInfo.processInfo.systemUptime
        if down, !duplicateFilter.accept(device: device, usage: usage, interface: interface, time: now) { return }
        let app = exclusion == .details ? nil : frontApp
        recorder.handle(KeyEvent(device: device, usage: usage, down: down, time: now, date: Date(),
                                 appBundleID: app?.bundleID, appName: app?.name,
                                 profile: profiles[device]?.index, recordsShortcuts: exclusion == nil), into: &stats)
        if down {
            statsDirty = true
            noteActivity(at: now)
            checkDailyLimit()
        }
    }

    // MARK: Exclusions, breaks and display settings

    func exclusionLevel(_ bundleID: String?) -> ExclusionLevel? {
        guard let bundleID else { return nil }
        return settings.excludedApps.first { $0.bundleID == bundleID }?.level
    }

    func addExcludedApp(bundleID: String, name: String, level: ExclusionLevel = .everything) {
        guard !settings.excludedApps.contains(where: { $0.bundleID == bundleID }) else { return }
        settings.excludedApps.append(ExcludedApp(bundleID: bundleID, name: name, level: level))
        settings.excludedApps.sort { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        saveSettings()
    }

    func setExclusionLevel(_ level: ExclusionLevel, for bundleID: String) {
        guard let i = settings.excludedApps.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        settings.excludedApps[i].level = level
        saveSettings()
    }

    func removeExcludedApp(_ bundleID: String) {
        settings.excludedApps.removeAll { $0.bundleID == bundleID }
        saveSettings()
    }

    /// Recently used apps that are not excluded yet, for the "Add" menu.
    var excludableApps: [(bundleID: String, name: String)] {
        let excluded = Set(settings.excludedApps.map(\.bundleID))
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .compactMap { a in a.bundleIdentifier.map { ($0, a.localizedName ?? $0) } }
            .filter { !excluded.contains($0.0) }
            .sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }
    }

    func setSkipSecureInput(_ on: Bool) { settings.skipSecureInput = on; saveSettings() }

    func setMenuBarContent(_ c: MenuBarContent) { settings.menuBarContent = c; saveSettings() }
    func setMenuBarSymbol(_ s: MenuBarSymbol) { settings.menuBarSymbol = s; saveSettings() }
    func setMenuBarBattery(_ on: Bool) { settings.menuBarBattery = on; saveSettings() }

    func setUnits(_ u: UnitSystem) {
        settings.units = u
        applyDisplaySettings()
        saveSettings()
    }

    func setBatteryThreshold(_ percent: Int) {
        settings.batteryThreshold = percent
        applyDisplaySettings()
        saveSettings()
        checkBatteries()
    }

    func setBreakMinutes(_ minutes: Int) {
        settings.breakMinutes = minutes
        breakTimer = BreakTimer()
        saveSettings()
    }

    func finishWelcome() {
        settings.welcomeDone = true
        saveSettings()
    }

    private func applyDisplaySettings() {
        Format.units = settings.units
        KeyStats.dayStartHour = settings.dayStartHour
        breakTimer.idleReset = Double(settings.breakIdleMinutes) * 60
        batteryWatch.threshold = settings.batteryThreshold
        batteryWatch.rearm = settings.batteryThreshold + 10
    }

    private func noteActivity(at time: TimeInterval) {
        guard breakTimer.activity(at: time, minutes: settings.breakMinutes) else { return }
        // Not in the middle of a call, a presentation or a full-screen game: wait for it to end.
        if settings.breakHoldWhenBusy, BusyState.isBusy() { breakHeld = true; return }
        postBreakReminder()
    }

    private func postBreakReminder() {
        notify(id: "break", title: String(localized: "Time for a short break"),
               body: String(localized: "You have been typing and clicking for \(settings.breakMinutes) minutes. Stand up, look away from the screen, stretch your hands."),
               category: NotificationActions.breakCategory)
    }

    /// Minutes until the next break reminder while a stretch of work is going on.
    var minutesToBreak: Int? {
        guard settings.breakMinutes > 0, !settings.statsPaused,
              let s = breakTimer.remaining(at: ProcessInfo.processInfo.systemUptime, minutes: settings.breakMinutes) else { return nil }
        return Int((s / 60).rounded(.up))
    }

    private func checkDailyLimit() {
        let limit = settings.dailyKeyLimit
        guard limit > 0 else { return }
        let day = KeyStats.dayKey(Date())
        guard limitNotifiedDay != day, todayTotal >= limit else { return }
        limitNotifiedDay = day
        notify(id: "limit", title: String(localized: "Today’s limit reached"),
               body: String(localized: "Key presses today: \(todayTotal). Your limit is \(limit). A good moment to slow down."))
    }

    /// Posts a notification; needs a real app bundle (`swift run` has none).
    private func notify(id: String, title: String, body: String, category: String? = nil) {
        guard !simulated, Bundle.main.bundleURL.pathExtension == "app" else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            if let category { content.categoryIdentifier = category }
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
        }
    }

    // MARK: Finding Keycord

    func setShowInDock(_ on: Bool) { settings.showInDock = on; saveSettings(); applyDockPolicy() }

    /// In the Dock while the window is open, or always if the user asked for it.
    func applyDockPolicy() {
        guard !simulated else { return }
        NSApp.setActivationPolicy(settings.showInDock || mainWindowOpen ? .regular : .accessory)
    }

    func hotkey(for action: HotkeyAction) -> HotkeyChoice {
        action == .openWindow ? settings.openHotkey : settings.pauseHotkey
    }

    func setHotkey(_ choice: HotkeyChoice, for action: HotkeyAction) {
        switch action {
        case .openWindow: settings.openHotkey = choice
        case .togglePause: settings.pauseHotkey = choice
        }
        saveSettings()
        registerHotkey(action)
    }

    private func registerHotkeys() {
        guard !simulated else { return }
        Hotkeys.shared.onPress = { [weak self] action in self?.hotkeyPressed(action) }
        for a in HotkeyAction.allCases { registerHotkey(a) }
    }

    private func registerHotkey(_ action: HotkeyAction) {
        guard !simulated else { return }
        if Hotkeys.shared.set(hotkey(for: action), for: action) { hotkeyTaken.remove(action) } else { hotkeyTaken.insert(action) }
    }

    private func hotkeyPressed(_ action: HotkeyAction) {
        switch action {
        case .openWindow: NotificationCenter.default.post(name: .keycordOpenWindow, object: nil)
        case .togglePause: setStatsPaused(!settings.statsPaused)
        }
    }

    // MARK: Adaptability

    func setDayStartHour(_ hour: Int) {
        settings.dayStartHour = hour
        applyDisplaySettings()
        saveSettings()
    }

    func setDailyKeyLimit(_ limit: Int) {
        settings.dailyKeyLimit = limit
        limitNotifiedDay = limit > 0 && todayTotal >= limit ? KeyStats.dayKey(Date()) : nil
        saveSettings()
    }

    func setBreakIdleMinutes(_ minutes: Int) {
        settings.breakIdleMinutes = minutes
        applyDisplaySettings()
        saveSettings()
    }

    func setBreakHoldWhenBusy(_ on: Bool) { settings.breakHoldWhenBusy = on; saveSettings() }
    func setMenuShowDevices(_ on: Bool) { settings.menuShowDevices = on; saveSettings() }
    func setMenuShowControls(_ on: Bool) { settings.menuShowControls = on; saveSettings() }

    /// nil: automatic.
    func setHeatmapLayout(_ layout: PhysicalLayout?, for id: String) {
        settings.heatmapLayouts[id] = layout
        saveSettings()
    }

    /// The key shape a device's heatmap uses: the user's choice, else what its presses show,
    /// else the Mac's own keyboard type for the built-in keyboard.
    func heatmapLayout(for id: String) -> PhysicalLayout {
        if let chosen = settings.heatmapLayouts[id] { return chosen }
        let builtIn = devices.first { $0.id == id }?.transport == .builtIn
        return PhysicalLayout.guess(perKey: stats.devices[id]?.perKey ?? [:], fallback: builtIn ? Self.macKeyboardType : .ansi)
    }

    func heatmapRows(for id: String) -> [[KeyboardLayout.Key]] {
        let layout = heatmapLayout(for: id)
        let apple = devices.first { $0.id == id }.map { $0.vendorID == 0x05AC || $0.vendorID == 0x004C } ?? false
        return KeyboardLayout.rows(for: layout, appleISO: apple && layout == .iso)
    }

    /// The type of keyboard macOS last saw typing: ANSI, ISO or JIS.
    static var macKeyboardType: PhysicalLayout {
        switch Int(KBGetLayoutType(Int16(LMGetKbdType()))) {
        case kKeyboardISO: return .iso
        case kKeyboardJIS: return .jis
        default: return .ansi
        }
    }

    /// Removes an app from every per-app list. Totals stay.
    func forgetApp(_ bundleID: String) {
        guard stats.forgetApp(bundleID) else { return }
        statsDirty = true
        saveStats(force: true)
    }

    // MARK: Automatic backups

    var backupFolder: URL {
        let dir = Storage.directory.appendingPathComponent("Backups", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Newest first.
    var automaticBackups: [(day: String, url: URL)] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: backupFolder.path)) ?? []
        return AutoBackup.newestFirst(names).compactMap { n in AutoBackup.day(of: n).map { ($0, backupFolder.appendingPathComponent(n)) } }
    }

    /// One backup a day, kept for a week. An empty Keycord (a damaged file that failed to load)
    /// is never backed up, so it cannot push good backups out.
    func backUpIfDue() {
        guard !simulated, stats.devices.values.contains(where: \.hasActivity) else { return }
        let url = backupFolder.appendingPathComponent(AutoBackup.fileName())
        guard !FileManager.default.fileExists(atPath: url.path), let data = try? backupData() else { return }
        try? data.write(to: url, options: .atomic)
        let names = (try? FileManager.default.contentsOfDirectory(atPath: backupFolder.path)) ?? []
        for old in AutoBackup.expired(names) { try? FileManager.default.removeItem(at: backupFolder.appendingPathComponent(old)) }
    }

    // MARK: Input that stops arriving

    /// Closes and reopens the HID listeners (after sleep, or when input stopped arriving).
    private func restartCapture() {
        guard !simulated else { return }
        capture.stop()
        pointerCapture.stop()
        watchdog.restarted()
        refreshAccess(startIfGranted: true)
    }

    private func inputStopped(device: String, at time: TimeInterval) {
        if debugPointer { debug("watchdog: no HID input from \(device) while it moves the cursor") }
        if let last = stallRestartAt, time - last < 300 {
            // A restart did not help: tell the user.
            inputStalled = true
            watchdog.restarted()
        } else {
            stallRestartAt = time
            restartCapture()
        }
    }

    // MARK: Backup

    func backupData() throws -> Data {
        commitDistances()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(Backup(settings: settings, stats: stats))
    }

    /// Replaces everything with a backup. Throws, changing nothing, if the file is not one.
    func restore(from data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let backup = try decoder.decode(Backup.self, from: data)
        guard backup.app == "Keycord" else { throw CocoaError(.fileReadCorruptFile) }
        pendingDistance = [:]
        stats = backup.stats
        var restored = backup.settings
        restored.welcomeDone = true
        settings = restored
        applyDisplaySettings()
        saveSettings()
        saveStats(force: true)
        reapplyAllRemaps()
        syncPointer()
    }

    func resetAllStats() {
        pendingDistance = [:]
        stats = KeyStats()
        saveStats(force: true)
    }

    private func analogPresses(_ device: String, _ peaks: [Double]) {
        guard !settings.statsPaused, !peaks.isEmpty else { return }
        stats.update(device) { s in for p in peaks { s.depthBuckets[DepthTracker.bucket(p)] += 1 } }
        statsDirty = true
    }

    private func startAnalog(for d: KeyboardDevice) {
        guard !simulated, analogMonitors[d.id] == nil, access == .granted, !settings.statsPaused,
              let iface = DeviceMonitor.allInterfaces(vendorID: d.vendorID, productID: d.productID,
                                                      usagePage: AnalogProtocol.usagePage).first else { return }
        let m = AnalogMonitor(deviceID: d.id, interfaceID: iface)
        m.onPresses = { [weak self] peaks in MainActor.assumeIsolated { self?.analogPresses(d.id, peaks) } }
        m.start()
        analogMonitors[d.id] = m
    }

    private func syncAnalog() {
        let wanted = access == .granted && !settings.statsPaused
        for d in wootingDevices where wanted { startAnalog(for: d) }
        for (id, m) in analogMonitors where !wanted || !devices.contains(where: { $0.id == id }) {
            m.stop(); analogMonitors[id] = nil
        }
    }

    func saveStats(force: Bool = false) {
        guard !simulated else { return }
        commitDistances()
        guard statsDirty || force else { return }
        Storage.save(stats, to: "stats.json")
        statsDirty = false
    }

    var todayTotal: Int { keyboards.reduce(0) { $0 + (stats.devices[$1.id]?.today() ?? 0) } }

    /// `until`: resume by itself then; nil pauses until turned back on.
    func setStatsPaused(_ paused: Bool, until: Date? = nil) {
        settings.statsPaused = paused
        settings.pausedUntil = paused ? until : nil
        saveSettings()
        if paused { capture.stop(); syncPointer(); syncAnalog() } else { refreshAccess(startIfGranted: true) }
    }

    // MARK: Pointer stats

    func setPointerTracking(_ on: Bool) {
        settings.pointerTracking = on
        saveSettings()
        syncPointer()
    }

    /// Pointer counting runs on the same terms as key counting: Input Monitoring granted and
    /// not paused, plus its own switch. Without HID access the device cannot be told, so
    /// nothing is counted rather than guessed.
    private func syncPointer() {
        guard !simulated else { return }
        let wanted = access == .granted && !settings.statsPaused && settings.pointerTracking
        if wanted {
            if pointerCapture.start() == kIOReturnSuccess { pointerMonitor.start() }
        } else {
            pointerMonitor.stop()
            pointerCapture.stop()
            commitDistances()
        }
    }

    var pointerTrackingActive: Bool { pointerMonitor.isRunning }

    /// Maps every event service below each pointing device's HID interfaces to the device, so a
    /// pointer event's sender names its device exactly.
    private func rebuildSenders() {
        guard !simulated else { return }
        var map: [UInt64: String] = [:]
        for d in devices where d.kind.isPointer || d.hasPointer {
            for i in d.interfaces where DeviceCatalog.isPointer(usages: Set(i.usages)) {
                for id in HIDRegistry.descendants(of: i.registryID) { map[id] = d.id }
            }
        }
        attribution.senders = map
        if debugPointer { debug("senders \(map.count): " + map.map { "\(String($0.key, radix: 16))=\($0.value)" }.sorted().joined(separator: " ")) }
    }

    private func pointerActivity(interface: UInt64, page: UInt32) {
        if interfaceToDevice[interface] == nil { monitor.rebuild() }
        guard let device = interfaceToDevice[interface] else { return }
        if debugPointer { debug("HID \(device) iface \(interface) page \(String(format: "0x%X", page))") }
        // Only movement values (X, Y, wheel) prove a device's input arrives while it moves the
        // cursor; a trackpad that reports clicks but not movement this way is never judged.
        if page == 0x01 { watchdog.hid(device: device, at: ProcessInfo.processInfo.systemUptime) }
        if inputStalled { inputStalled = false; stallRestartAt = nil }
        // Vendor pages are listened to only in --debug-pointer, to see what a device sends.
        guard page == 0x01 || page == 0x09 || page == 0x0C else { return }
        attribution.activity(device: device, at: ProcessInfo.processInfo.systemUptime)
    }

    private func pointerAction(_ action: PointerAction, at time: TimeInterval, origin: PointerOrigin) {
        guard !settings.statsPaused else { return }
        pendingPointer.append((action, time, origin))
        guard !pointerFlushScheduled else { return }
        pointerFlushScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            MainActor.assumeIsolated { self?.flushPointer() }
        }
    }

    /// Where an event with no HID activity nearby goes: an external trackpad, the laptop's
    /// trackpad, or the only mouse or trackpad there is.
    private var pointerFallbacks: [String] {
        let external = devices.filter { $0.kind == .trackpad && $0.transport != .builtIn }.map(\.id)
        let builtIn = devices.filter { $0.transport == .builtIn && $0.hasPointer }.map(\.id)
        let fallbacks = external + builtIn
        if !fallbacks.isEmpty { return fallbacks }
        let pointers = devices.filter { $0.kind.isPointer || $0.hasPointer }
        return pointers.count == 1 ? [pointers[0].id] : []
    }

    private func flushPointer() {
        pointerFlushScheduled = false
        let batch = pendingPointer
        pendingPointer = []
        let fallbacks = pointerFallbacks
        let mice = devices.filter { $0.kind == .mouse || ($0.hasPointer && $0.kind == .keyboard && $0.transport == .receiver) }.map(\.id)
        var changed = false
        let exclusion = exclusionLevel(frontApp?.bundleID)
        if exclusion == .everything { return }
        let app = exclusion == .details ? nil : frontApp
        for (action, time, origin) in batch {
            if let sender = origin.sender, attribution.senders[sender] == nil, time - senderRebuildAt > 5 {
                // A service that appeared after the device did (a trackpad driver loading late).
                senderRebuildAt = time
                rebuildSenders()
            }
            var isScroll = false
            if case .scroll = action { isScroll = true }
            let device = attribution.device(at: time, origin: origin, isScroll: isScroll, fallbacks: fallbacks, mice: mice)
            // macOS names the device that moved the cursor; its HID input should have arrived too.
            let moved: Bool
            switch action { case .move, .scroll: moved = !origin.momentum; default: moved = false }
            if moved, let sender = origin.sender, !origin.synthesized, let named = attribution.senders[sender],
               watchdog.screenEvent(device: named, at: time) {
                inputStopped(device: named, at: time)
            }
            if debugPointer {
                let how = origin.sender.map { attribution.senders[$0] != nil ? "sender \(String($0, radix: 16))" : "unknown sender \(String($0, radix: 16))" }
                    ?? (origin.synthesized ? "posted" : origin.momentum ? "momentum" : "no sender")
                debug("event \(action) at \(String(format: "%.3f", time)) \(how) -> \(device ?? "none")")
            }
            guard let device, isCounted(device) else { continue }
            switch action {
            case .move(let mm): pendingDistance[device, default: (0, 0)].travel += mm
            case .scroll(let mm): pendingDistance[device, default: (0, 0)].scroll += mm
            case .click, .gesture:
                pointerRecorder.record(action, device: device, app: app, into: &stats)
                changed = true
                noteActivity(at: time)
            }
        }
        if changed { statsDirty = true }
        if !pendingDistance.isEmpty && !distanceCommitScheduled {
            distanceCommitScheduled = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                MainActor.assumeIsolated { self?.commitDistances() }
            }
        }
    }

    private func commitDistances() {
        distanceCommitScheduled = false
        guard !pendingDistance.isEmpty else { return }
        for (device, d) in pendingDistance {
            pointerRecorder.record(.move(mm: d.travel), device: device, into: &stats)
            pointerRecorder.record(.scroll(mm: d.scroll), device: device, into: &stats)
        }
        pendingDistance = [:]
        statsDirty = true
    }

    /// Today's clicks on every counted mouse, trackpad and laptop.
    var todayClicks: Int {
        let today = KeyStats.dayKey(Date())
        return devices.reduce(0) { $0 + (stats.devices[$1.id]?.pointer?.dailyClicks[today] ?? 0) }
    }

    func resetStats(for id: String) {
        stats.reset(device: id)
        saveStats(force: true)
    }

    // MARK: Wooting profiles

    func deviceName(_ id: String) -> String {
        if let custom = settings.customNames[id], !custom.isEmpty { return custom }
        guard let d = devices.first(where: { $0.id == id }) else { return settings.deviceNames[id] ?? id }
        // Two identical keyboards: number them in a stable order so they can be told apart.
        let twins = devices.filter { $0.name == d.name && settings.customNames[$0.id]?.isEmpty != false }
        guard twins.count > 1, let n = twins.map(\.id).sorted().firstIndex(of: id) else { return d.name }
        return "\(d.name) #\(n + 1)"
    }

    /// The name the keyboard reports, before any rename.
    func originalName(_ id: String) -> String {
        devices.first(where: { $0.id == id })?.name ?? settings.deviceNames[id] ?? id
    }

    func setCustomName(_ id: String, _ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        settings.customNames[id] = trimmed.isEmpty || trimmed == originalName(id) ? nil : name
        saveSettings()
    }

    func profileName(_ id: String, _ index: Int) -> String {
        let custom = settings.profileNames[id]?[safe: index] ?? ""
        return custom.isEmpty ? String(localized: "Profile \(index + 1)") : custom
    }

    func setProfileName(_ id: String, _ index: Int, _ name: String) {
        var names = settings.profileNames[id] ?? Array(repeating: "", count: WootingProtocol.profileCount)
        names[index] = name
        settings.profileNames[id] = names
        saveSettings()
    }

    func refreshProfiles() { wootingDevices.forEach(refreshProfile) }

    func refreshProfile(_ d: KeyboardDevice) {
        if simulated { if profiles[d.id] == nil { profiles[d.id] = .active(d.productID % 3) }; return }
        guard let cfg = d.wootingConfigInterface else { return }
        if case .switching = profiles[d.id] { return }
        hidQueue.async {
            let result = Result { try WootingClient(configInterfaceID: cfg.id, multiReport: cfg.multiReport).currentProfile() }
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    if case .switching = self?.profiles[d.id] { return }
                    switch result {
                    case .success(let i): self?.profiles[d.id] = .active(i)
                    case .failure(let e): self?.profiles[d.id] = .failed("\(e)")
                    }
                }
            }
        }
    }

    func switchProfile(_ d: KeyboardDevice, to index: Int) {
        guard let cfg = d.wootingConfigInterface, profiles[d.id]?.index != index else { return }
        profiles[d.id] = .switching(to: index)
        if simulated {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                MainActor.assumeIsolated { self?.profiles[d.id] = .active(index) }
            }
            return
        }
        hidQueue.async {
            let result = Result { try WootingClient(configInterfaceID: cfg.id, multiReport: cfg.multiReport).activateProfile(index) }
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    switch result {
                    case .success(let got) where got == index: self?.profiles[d.id] = .active(got)
                    case .success(let got): self?.profiles[d.id] = .failed(String(localized: "Asked for profile \(index + 1), the keyboard reports \(got + 1)"))
                    case .failure(let e): self?.profiles[d.id] = .failed("\(e)")
                    }
                }
            }
        }
    }

    func rules(for id: String) -> ProfileRules { settings.profileRules[id] ?? ProfileRules() }

    func setRules(_ rules: ProfileRules, for id: String) {
        settings.profileRules[id] = rules
        saveSettings()
    }

    private func appActivated(_ app: NSRunningApplication?) {
        guard let app, let bundleID = app.bundleIdentifier, bundleID != Bundle.main.bundleIdentifier else { return }
        frontApp = (bundleID, app.localizedName ?? bundleID)
        // Offer only apps with a Dock presence for profile rules (not loginwindow or agents).
        if app.activationPolicy == .regular { lastApp = frontApp }
        // Debounce Cmd-Tab sweeps so the keyboard is not switched for apps merely passed over.
        autoSwitchWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                for d in self.wootingDevices {
                    if let target = self.rules(for: d.id).target(for: bundleID) { self.switchProfile(d, to: target) }
                }
            }
        }
        autoSwitchWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    // MARK: VIA

    private func loadVIA(_ d: KeyboardDevice) {
        if simulated { viaInfo[d.id] = VIAInfo(protocolVersion: 0x0C, layers: 4, uptime: 3600 * 5 + 1260); return }
        guard let iface = d.viaInterface else { return }
        hidQueue.async {
            let info = try? VIAClient(rawHIDInterfaceID: iface).info()
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.viaInfo[d.id] = info } }
        }
    }

    // MARK: Remaps

    static func modelKey(_ d: KeyboardDevice) -> String { String(format: "%04x:%04x", d.vendorID, d.productID) }

    func remaps(for d: KeyboardDevice) -> Set<RemapPreset> { settings.remaps[Self.modelKey(d)] ?? [] }

    func setRemap(_ preset: RemapPreset, on: Bool, for d: KeyboardDevice) {
        var set = remaps(for: d)
        if on { set.subtract(preset.conflicts); set.insert(preset) } else { set.remove(preset) }
        settings.remaps[Self.modelKey(d)] = set.isEmpty ? nil : set
        saveSettings()
        applyRemap(for: d, force: true)
    }

    private func applyRemap(for d: KeyboardDevice, force: Bool = false) {
        let presets = remaps(for: d)
        guard force || !presets.isEmpty else { return }
        // Simulated keyboards share real models' IDs: never touch hidutil for them.
        if simulated { remapActive[d.id] = presets.flatMap(\.pairs); return }
        let vid = d.vendorID, pid = d.productID, id = d.id
        hidQueue.async {
            Remap.apply(presets, vendorID: vid, productID: pid)
            let active = Remap.current(vendorID: vid, productID: pid)
            DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { self?.remapActive[id] = active } }
        }
    }

    private func reapplyAllRemaps() { devices.forEach { applyRemap(for: $0) } }

    /// Remaps are active only while Keycord runs, so quitting gives the keyboard back unchanged.
    private func clearRemapsOnQuit() {
        guard !simulated else { return }
        for d in devices where !remaps(for: d).isEmpty {
            Remap.apply([], vendorID: d.vendorID, productID: d.productID)
        }
    }

    // MARK: Misc

    /// For `--snapshot --demo` only: fill counts in memory (never saved) to check the populated UI.
    func loadDemoStats() {
        var s = KeyStats()
        var rec = StatsRecorder()
        let cal = Calendar.current
        let words = "the quick brown fox jumps over the lazy dog while keycord counts every press".map { $0 }
        let apps = [("com.apple.dt.Xcode", "Xcode"), ("com.tinyspeck.slackmacgap", "Slack"),
                    ("com.apple.Notes", "Notes"), ("com.google.Chrome", "Chrome")]
        var t = 0.0
        func usage(_ c: Character) -> UInt16 { c == " " ? 0x2C : 0x04 + UInt16((c.asciiValue ?? 97) - 97) }
        for (n, d) in devices.enumerated() where d.transport != .builtIn && d.kind == .keyboard {
            // In --simulate, stagger the history so each keyboard looks different.
            let days = simulated ? 3 + (n * 5) % 12 : 12
            for back in 0..<days where back != 8 {
                let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -back, to: Date())!)
                for (slot, hour) in [9, 10, 11, 14, 15, 16, 21, 22].enumerated() {
                    let reps = (back * 7 + slot * 3 + n) % 5 + (hour >= 21 ? 4 : 1)
                    let app = apps[(slot + back) % apps.count]
                    let profile = hour >= 21 ? 2 : 0
                    for r in 0..<reps {
                        var date = cal.date(byAdding: .minute, value: hour * 60 + r * 3, to: day)!
                        let speed = 0.16 + Double((back + r) % 4) * 0.03
                        for c in words {
                            for down in [true, false] {
                                rec.handle(KeyEvent(device: d.id, usage: usage(c), down: down, time: t, date: date,
                                                    appBundleID: app.0, appName: app.1, profile: profile), into: &s)
                                t += down ? 0.04 : speed - 0.04
                            }
                            date += speed
                        }
                        let chords: [([UInt16], UInt16)] = [([0xE3], 0x06), ([0xE3], 0x19), ([0xE3], 0x1D), ([0xE3], 0x16), ([0xE1, 0xE3], 0x1D), ([0xE3], 0x2B)]
                        for (mods, key) in chords.prefix((r % 6) + 1) {
                            for m in mods { rec.handle(KeyEvent(device: d.id, usage: m, down: true, time: t, date: date), into: &s) }
                            rec.handle(KeyEvent(device: d.id, usage: key, down: true, time: t + 0.05, date: date, appBundleID: app.0, appName: app.1, profile: profile), into: &s)
                            rec.handle(KeyEvent(device: d.id, usage: key, down: false, time: t + 0.1, date: date), into: &s)
                            for m in mods { rec.handle(KeyEvent(device: d.id, usage: m, down: false, time: t + 0.15, date: date), into: &s) }
                        }
                        for _ in 0..<(r % 4) { rec.handle(KeyEvent(device: d.id, usage: 0x2A, down: true, time: t, date: date), into: &s) }
                        t += 3
                        rec.flush(now: t, into: &s)
                    }
                }
            }
            if d.capabilities.contains(.wootingProfiles) {
                s.update(d.id) { st in
                    st.depthBuckets = [0, 3, 8, 14, 22, 30, 41, 55, 60, 52, 44, 38, 31, 28, 30, 36, 48, 70, 120, 410]
                }
            }
        }
        // A second, unplugged keyboard so the odometer has something to compare.
        let other = "3434:0a30:demo"
        settings.deviceNames[other] = "Keychron Q3"
        for back in 20..<60 where back % 3 != 0 {
            let day = cal.date(byAdding: .day, value: -back, to: Date())!
            for i in 0..<(400 + back * 7) { s.record(device: other, usage: 0x04 + UInt16(i % 26), at: day) }
        }
        loadDemoPointer(into: &s)
        stats = s
        access = .granted
    }

    /// Demo clicks, travel, scrolling and gestures for every mouse, trackpad and laptop.
    private func loadDemoPointer(into s: inout KeyStats) {
        let cal = Calendar.current
        var rec = PointerRecorder()
        var seed: UInt64 = 0x9E37_79B9
        func rand() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Double(seed >> 11) / Double(1 << 53)
        }
        // Where people click: content, a sidebar, toolbars, the menu bar and the Dock.
        let spots: [(x: Double, y: Double, dx: Double, dy: Double, weight: Double)] = [
            (0.55, 0.45, 0.22, 0.25, 0.42), (0.12, 0.35, 0.06, 0.22, 0.2), (0.5, 0.07, 0.3, 0.02, 0.12),
            (0.04, 0.008, 0.03, 0.004, 0.06), (0.9, 0.008, 0.06, 0.004, 0.06), (0.5, 0.975, 0.22, 0.01, 0.08),
            (0.82, 0.6, 0.05, 0.05, 0.06),
        ]
        func spot(_ display: (String, Int, Int)) -> ScreenSpot {
            var r = rand(), pick = spots[0]
            for sp in spots { r -= sp.weight; if r <= 0 { pick = sp; break } }
            let x = min(max(pick.x + (rand() * 2 - 1) * pick.dx, 0), 0.999)
            let y = min(max(pick.y + (rand() * 2 - 1) * pick.dy, 0), 0.999)
            return ScreenSpot(name: display.0, width: display.1, height: display.2, x: x, y: y)
        }
        let laptop = ("Built-in Retina Display", 1512, 982)
        let monitor = ("Studio Display", 2560, 1440)
        let apps = [("com.apple.finder", "Finder"), ("com.google.Chrome", "Chrome"), ("com.figma.Desktop", "Figma"),
                    ("com.apple.dt.Xcode", "Xcode"), ("com.tinyspeck.slackmacgap", "Slack")]
        let pointers = devices.filter { $0.kind.isPointer || ($0.transport == .builtIn && $0.hasPointer) }
        for (n, d) in pointers.enumerated() {
            let trackpad = d.kind == .trackpad || d.transport == .builtIn
            let days = simulated ? 4 + (n * 7) % 14 : 14
            for back in 0..<days where back % 6 != 5 {
                let day = cal.startOfDay(for: cal.date(byAdding: .day, value: -back, to: Date())!)
                // With several pointing devices, each takes some of the hours, as on a real desk.
                for (slot, hour) in [9, 10, 11, 13, 14, 15, 16, 20].enumerated() where !simulated || (slot + n) % 3 == 0 || slot == n % 8 {
                    let clicks = Int(20 + rand() * 60) + (hour == 14 ? 40 : 0)
                    for i in 0..<clicks {
                        let date = cal.date(byAdding: .second, value: hour * 3600 + i * 50, to: day)!
                        let r = rand()
                        let button = r < 0.84 ? 0 : r < 0.95 ? 1 : trackpad ? 0 : r < 0.97 ? 2 : r < 0.99 ? 3 : 4
                        let app = apps[(i / 7 + hour + n) % apps.count]
                        rec.record(.click(button: button, clickCount: rand() < 0.14 ? 2 : 1,
                                          spot: spot(trackpad ? laptop : (rand() < 0.85 ? monitor : laptop))),
                                   device: d.id, at: date, app: app, into: &s)
                        if i % 9 == 0 { rec.record(.move(mm: 900 + rand() * 1400), device: d.id, at: date, into: &s) }
                        if i % 6 == 0 { rec.record(.scroll(mm: 400 + rand() * 1600), device: d.id, at: date, into: &s) }
                        if trackpad, i % 11 == 0 {
                            let g: Gesture = rand() < 0.45 ? .pinch : rand() < 0.6 ? .swipe : rand() < 0.7 ? .smartZoom : .rotate
                            rec.record(.gesture(g), device: d.id, at: date, into: &s)
                        }
                    }
                }
            }
        }
    }

    private func saveSettings() {
        guard !simulated else { return }
        Storage.save(settings, to: "settings.json")
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("Keycord: launch at login failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
