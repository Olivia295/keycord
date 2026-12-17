import Foundation

/// The languages Keycord ships, for its own language picker.
public enum ShippedLanguages {
    /// `Bundle.localizations` names a language once per source: Info.plist's
    /// CFBundleLocalizations and the .lproj folder. Each language is listed once here, without
    /// "Base" and the en-XA pseudo-locale, sorted by its own name.
    public static func list(from localizations: [String]) -> [String] {
        var seen = Set<String>()
        return localizations
            .filter { $0 != "Base" && !$0.hasPrefix("en-X") }
            .filter { seen.insert($0.replacingOccurrences(of: "_", with: "-").lowercased()).inserted }
            .sorted { endonym($0).localizedStandardCompare(endonym($1)) == .orderedAscending }
    }

    /// The language's name in that language: "Deutsch", "日本語", "简体中文".
    public static func endonym(_ code: String) -> String {
        let name = Locale(identifier: code).localizedString(forIdentifier: code) ?? code
        return name.prefix(1).uppercased() + name.dropFirst()
    }
}
