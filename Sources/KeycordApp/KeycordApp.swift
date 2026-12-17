import SwiftUI
import KeycordCore

@main
struct KeycordApp: App {
    @State private var state: AppState
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    init() {
        AppLocale.apply()
        // Menu bar only, even when run unbundled with `swift run`.
        NSApplication.shared.setActivationPolicy(.accessory)
        let state = AppState()
        _state = State(initialValue: state)

        // `Keycord --snapshot <dir>`: render the menu with live data to PNGs (light + dark), then quit.
        // Used to check the UI without opening the menu by hand.
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            let dir = URL(fileURLWithPath: args[i + 1])
            let demo = args.contains("--demo")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                MainActor.assumeIsolated {
                    if demo && !state.simulated { state.loadDemoStats() }
                    let tag = state.simulated ? "sim" : demo ? "demo" : ""
                    func name(_ base: String) -> String { tag.isEmpty ? base : "\(base)-\(tag)" }
                    Snapshot.render(state: state, to: dir, prefix: name("menu"))
                    Snapshot.renderPage(.typing, state: state, to: dir, prefix: name("stats"))
                    Snapshot.renderPage(.pointing, state: state, to: dir, prefix: name("pointer"))
                    Snapshot.renderPage(nil, state: state, to: dir, prefix: name("overview"))
                    for pane in SettingsPane.allCases {
                        Snapshot.renderWindow(state: state, to: dir, prefix: name("settings-\(pane.rawValue)"), settings: pane)
                    }
                    Snapshot.renderWindow(state: state, to: dir, prefix: name("setup"), setup: true)
                    Snapshot.renderWindow(state: state, to: dir, prefix: name("welcome"), welcome: true)
                }
                exit(0)
            }
        }
        // `Keycord --window`: open the Keycord window at launch.
        // `--capture-window <png>` also saves what the live window shows, for UI checks.
        // A new install opens it once too, so the welcome sheet is seen.
        let firstRun = !state.settings.welcomeDone && !state.simulated && !args.contains("--snapshot")
        if args.contains("--window") || args.contains("--capture-window") || firstRun {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                NotificationCenter.default.post(name: .keycordOpenWindow, object: nil)
            }
        }
        if let i = args.firstIndex(of: "--capture-window"), i + 1 < args.count {
            let url = URL(fileURLWithPath: args[i + 1])
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                MainActor.assumeIsolated { Snapshot.captureLiveWindow(to: url) }
                fflush(stdout)
                exit(0)
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView(state: state)
        } label: {
            MenuBarLabel(state: state)
        }
        .menuBarExtraStyle(.window)

        Window("Keycord", id: "main") {
            MainWindow(state: state)
        }
        .defaultSize(width: 1120, height: 880)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(before: .sidebar) {
                Button("Overview") { state.windowSelection = .overview }.keyboardShortcut("0")
                Button("Typing") { state.windowPane = .typing }.keyboardShortcut("1")
                Button("Pointing") { state.windowPane = .pointing }.keyboardShortcut("2")
                Button("Setup") { state.windowPane = .setup }.keyboardShortcut("3")
                Divider()
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { state.windowSelection = .settings(.general) }.keyboardShortcut(",")
            }
        }
    }
}

extension Notification.Name {
    static let keycordOpenWindow = Notification.Name("keycord.openWindow")
}

/// Opening Keycord again while it runs (Finder, Spotlight, `open`) shows the window.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        NotificationCenter.default.post(name: .keycordOpenWindow, object: nil)
        return false
    }
}

struct MenuBarLabel: View {
    let state: AppState
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        label
            // The label is always on screen, so it hosts the "open the window" request.
            .onReceive(NotificationCenter.default.publisher(for: .keycordOpenWindow)) { _ in
                openWindow(id: "main")
                NSApp.activate(ignoringOtherApps: true)
            }
    }

    var label: some View { MenuBarLabelContent(state: state) }
}

/// The menu bar item: the chosen icon, today's counts if asked for, and a low battery level.
struct MenuBarLabelContent: View {
    let state: AppState

    var body: some View {
        let text = Self.text(state)
        Group {
            if text.isEmpty {
                Image(systemName: symbol)
            } else {
                Label(text, systemImage: symbol).labelStyle(.titleAndIcon)
            }
        }
        // VoiceOver reads what the icon means, not the symbol's name.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    var accessibilityText: String {
        if state.needsAttention { return String(localized: "Keycord, not counting") }
        if state.settings.statsPaused { return String(localized: "Keycord, counting paused") }
        return String(localized: "Keycord, \(state.todayTotal) keys today")
    }

    var symbol: String {
        // Not counting for lack of Input Monitoring: show it here, not only inside the menu.
        if state.needsAttention { return "exclamationmark.triangle" }
        let s = state.settings.menuBarSymbol
        // The keyboard icon fills in while an external keyboard is connected, as before.
        if s == .keyboard, state.keyboards.contains(where: { $0.transport != .builtIn }) { return "keyboard.fill" }
        return s.systemName
    }

    static func text(_ state: AppState) -> String {
        func short(_ n: Int) -> String { n.formatted(.number.notation(.compactName)) }
        var parts: [String] = []
        switch state.settings.menuBarContent {
        case .icon:
            if let w = state.wootingDevices.first, let idx = state.profiles[w.id]?.index { parts.append((idx + 1).formatted()) }
        case .keys: parts.append(short(state.todayTotal))
        case .clicks: parts.append(short(state.todayClicks))
        case .both: parts.append("\(short(state.todayTotal)) · \(short(state.todayClicks))")
        }
        if state.settings.menuBarBattery, let low = state.lowBatteryDevices.compactMap(\.battery).min() {
            parts.append(Format.percent(Double(low) / 100))
        }
        return parts.joined(separator: "  ")
    }
}
