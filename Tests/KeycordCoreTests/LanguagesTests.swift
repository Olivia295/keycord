import XCTest
@testable import KeycordCore

final class LanguagesTests: XCTestCase {
    /// What `Bundle.main.localizations` returns for the built app: Info.plist's
    /// CFBundleLocalizations, then the .lproj folders, so every language twice.
    let fromBundle = ["en", "zh-Hans", "zh-Hant", "ja", "de", "Base", "en-XA",
                      "de", "zh-Hans", "ja", "en", "zh-Hant", "en-XA"]

    func testThePickerListsEachLanguageOnce() {
        let list = ShippedLanguages.list(from: fromBundle)
        XCTAssertEqual(list.count, Set(list).count, "no language twice")
        XCTAssertEqual(Set(list), ["en", "zh-Hans", "zh-Hant", "ja", "de"])
        XCTAssertFalse(list.contains("Base"))
        XCTAssertFalse(list.contains("en-XA"), "the pseudo-locale is for localization sweeps only")
    }

    func testLanguagesAreNamedInTheirOwnLanguageAndSortedByThatName() {
        XCTAssertEqual(ShippedLanguages.endonym("de"), "Deutsch")
        XCTAssertEqual(ShippedLanguages.endonym("ja"), "日本語")
        XCTAssertEqual(ShippedLanguages.endonym("zh-Hans"), "简体中文")
        let list = ShippedLanguages.list(from: fromBundle)
        let names = list.map(ShippedLanguages.endonym)
        XCTAssertEqual(names, names.sorted { $0.localizedStandardCompare($1) == .orderedAscending })
    }
}
