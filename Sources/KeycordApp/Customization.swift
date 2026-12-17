import SwiftUI
import KeycordCore

/// What the menu bar shows next to (or instead of) the icon.
enum MenuBarContent: String, Codable, CaseIterable, Identifiable {
    case icon, keys, clicks, both
    var id: Self { self }
    var title: LocalizedStringKey {
        switch self {
        case .icon: "Icon only"
        case .keys: "Keys today"
        case .clicks: "Clicks today"
        case .both: "Keys and clicks today"
        }
    }
}

enum MenuBarSymbol: String, Codable, CaseIterable, Identifiable {
    case keyboard, command, chart, cursor
    var id: Self { self }
    var systemName: String {
        switch self {
        case .keyboard: "keyboard"
        case .command: "command"
        case .chart: "chart.bar.fill"
        case .cursor: "cursorarrow.click.2"
        }
    }
    var title: LocalizedStringKey {
        switch self {
        case .keyboard: "Keyboard"
        case .command: "Command key"
        case .chart: "Chart"
        case .cursor: "Pointer"
        }
    }
}

/// How much Keycord leaves out while an app is in front.
enum ExclusionLevel: String, Codable, CaseIterable, Identifiable {
    /// Nothing is counted: no presses, clicks or distances.
    case everything
    /// Presses and clicks count toward totals, but not which app or which shortcut.
    case details
    var id: Self { self }
    var title: LocalizedStringKey {
        switch self {
        case .everything: "Count nothing"
        case .details: "Count, without app or shortcuts"
        }
    }
}

struct ExcludedApp: Codable, Hashable, Identifiable {
    var bundleID: String
    var name: String
    var level: ExclusionLevel
    var id: String { bundleID }
}

/// One file with everything Keycord keeps, for moving to a new Mac or keeping a copy.
struct Backup: Codable {
    var app = "Keycord"
    var format = 1
    var created = Date()
    var settings: Settings
    var stats: KeyStats
}

/// Which language the app uses. Stored where AppKit reads it at launch (`AppleLanguages` in
/// Keycord's own defaults), so a change takes effect after a relaunch, as in System Settings.
enum AppLanguage {
    static let key = "AppleLanguages"

    /// Languages Keycord ships, each once (the bundle lists every language twice).
    static var available: [String] { ShippedLanguages.list(from: Bundle.main.localizations) }

    /// The language's name in that language: "Deutsch", "日本語", "简体中文".
    static func endonym(_ code: String) -> String { ShippedLanguages.endonym(code) }

    /// nil: follow the Mac's language order.
    static var chosen: String? {
        get {
            // Only Keycord's own domain: the global list is the system's, not a choice.
            (UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?[key] as? [String])?.first
        }
        set {
            if let newValue { UserDefaults.standard.set([newValue], forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
    }

    /// The language the running app shows.
    static var current: String { Bundle.main.preferredLocalizations.first ?? "en" }

    static func relaunch() {
        let url = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }
}

/// Dates, weekday and month names follow the language Keycord shows, while numbers and units keep
/// the Mac's region. macOS applies a per-app language (Keycord's picker or System Settings) to
/// strings only; `Locale.current` would stay on the region's language, mixing "Dienstag" pages
/// with "Tuesday" dates. Must run before anything reads `Locale.current`.
enum AppLocale {
    static func apply() {
        let defaults = UserDefaults.standard
        var args = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        guard args["AppleLocale"] == nil,   // an explicit -AppleLocale wins
              let shown = Bundle.main.preferredLocalizations.first, shown != "Base",
              let format = defaults.string(forKey: "AppleLocale") else { return }
        let formatLocale = Locale(identifier: format)
        guard Locale(identifier: shown).language.languageCode != formatLocale.language.languageCode else { return }
        let region = formatLocale.region.map { "@rg=\($0.identifier.lowercased())zzzz" } ?? ""
        args["AppleLocale"] = shown.replacingOccurrences(of: "-", with: "_") + region
        defaults.setVolatileDomain(args, forName: UserDefaults.argumentDomain)
        NotificationCenter.default.post(name: NSLocale.currentLocaleDidChangeNotification, object: nil)
    }
}

extension PhysicalLayout {
    var title: String {
        switch self {
        case .ansi: String(localized: "ANSI (US)")
        case .iso: String(localized: "ISO (Europe)")
        case .jis: String(localized: "JIS (Japan)")
        }
    }
}

extension Text.TruncationMode {
    /// Twins are named "Keychron V1 #1" and "#2": cut those in the middle so the number stays.
    /// Other long names read better cut at the end.
    static func forDeviceName(_ name: String) -> Text.TruncationMode {
        name.range(of: #" #\d+$"#, options: .regularExpression) != nil ? .middle : .tail
    }
}
