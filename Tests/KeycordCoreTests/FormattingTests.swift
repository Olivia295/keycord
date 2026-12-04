import XCTest
@testable import KeycordCore

final class FormattingTests: XCTestCase {
    let us = Locale(identifier: "en_US"), de = Locale(identifier: "de_DE"), fr = Locale(identifier: "fr_FR")

    override func tearDown() {
        Format.units = .system
        KeyNames.layoutLabels = [:]
    }

    func testDistancesFollowTheChosenUnits() {
        Format.units = .metric
        XCTAssertEqual(Format.distance(meters: 2500, locale: us), "2.50 km")
        XCTAssertEqual(Format.distance(meters: 84.4, locale: us), "84 m")
        XCTAssertEqual(Format.distance(meters: 3.46, locale: us), "3.5 m")
        XCTAssertEqual(Format.distance(meters: 0.35, locale: us), "35 cm")
        XCTAssertEqual(Format.distance(meters: 2500, locale: de), "2,50 km", "German decimal comma")
        Format.units = .imperial
        XCTAssertEqual(Format.distance(meters: 1609.344 * 1.5, locale: us), "1.50 mi")
        XCTAssertEqual(Format.distance(meters: 30.48, locale: us), "100 ft")
        XCTAssertEqual(Format.distance(meters: 0.2032, locale: us), "8 in")
    }

    func testSystemUnitsFollowTheRegion() {
        Format.units = .system
        XCTAssertTrue(Format.usesImperial(us))
        XCTAssertFalse(Format.usesImperial(de))
        XCTAssertFalse(Format.usesImperial(Locale(identifier: "en_GB")))
    }

    func testPercentAndHourUseTheLocale() {
        // ICU writes no-break spaces (U+00A0, U+202F); compare them as plain spaces.
        func plain(_ s: String) -> String { s.replacingOccurrences(of: "\u{00A0}", with: " ").replacingOccurrences(of: "\u{202F}", with: " ") }
        XCTAssertEqual(Format.percent(0.42, locale: us), "42%")
        XCTAssertEqual(plain(Format.percent(0.42, locale: fr)), "42 %", "French puts a space before %")
        XCTAssertEqual(Format.percent(0.42, locale: Locale(identifier: "tr_TR")), "%42")
        XCTAssertEqual(plain(Format.hour(14, locale: us)), "2 PM")
        XCTAssertEqual(Format.hour(14, locale: de), "14 Uhr")
    }

    func testBreakReminderNeedsAnUnbrokenStretch() {
        var t = BreakTimer(idleReset: 300)
        XCTAssertFalse(t.activity(at: 0, minutes: 30))
        // Active every minute for 29 minutes: not yet.
        for m in 1..<30 { XCTAssertFalse(t.activity(at: Double(m) * 60, minutes: 30)) }
        XCTAssertTrue(t.activity(at: 30 * 60, minutes: 30), "30 minutes without a 5-minute pause")
        XCTAssertFalse(t.activity(at: 31 * 60, minutes: 30), "the next one needs another full stretch")
        // A 6-minute pause starts over.
        XCTAssertFalse(t.activity(at: 37 * 60, minutes: 30))
        for m in 38..<67 { XCTAssertFalse(t.activity(at: Double(m) * 60, minutes: 30)) }
        XCTAssertTrue(t.activity(at: 67 * 60, minutes: 30))
        var off = BreakTimer()
        XCTAssertFalse(off.activity(at: 0, minutes: 0))
        XCTAssertFalse(off.activity(at: 99_999, minutes: 0), "0 minutes is off")
    }

    func testKeyLabelsFollowTheKeyboardLayout() {
        XCTAssertEqual(KeyNames.label(0x14), "Q")
        // French AZERTY: the key in the US "Q" position types A, "A" types Q, "M" sits right of L.
        KeyNames.layoutLabels = [0x14: "A", 0x04: "Q", 0x33: "M"]
        XCTAssertEqual(KeyNames.label(0x14), "A")
        XCTAssertEqual(KeyNames.label(0x33), "M")
        XCTAssertEqual(StatsRecorder.shortcutLabel(held: [0xE3], usage: 0x14), "⌘A", "⌘A on AZERTY is recorded as ⌘A")
        XCTAssertEqual(KeyNames.displayName(0x2C), "Space", "named keys keep their names")
    }

    func testStoredShortcutNamesAreShownInTheUsersLanguage() {
        // Without a translation table (tests), names come back in English, unchanged.
        XCTAssertEqual(KeyNames.displayShortcut("⌘Space"), "⌘Space")
        XCTAssertEqual(KeyNames.displayShortcut("⌃⇧Tab"), "⌃⇧Tab")
        XCTAssertEqual(KeyNames.displayShortcut("⌘C"), "⌘C")
        XCTAssertEqual(KeyNames.displayShortcut("⌘Page Down"), "⌘Page Down", "the longest name wins over \"Down\"-like suffixes")
    }

    func testExcludedAppsCanKeepCountsWithoutShortcuts() {
        var stats = KeyStats()
        var rec = StatsRecorder()
        let d = "dev"
        rec.handle(KeyEvent(device: d, usage: 0xE3, down: true, time: 0), into: &stats)
        rec.handle(KeyEvent(device: d, usage: 0x06, down: true, time: 0.1, recordsShortcuts: false), into: &stats)
        rec.handle(KeyEvent(device: d, usage: 0x06, down: false, time: 0.2), into: &stats)
        rec.handle(KeyEvent(device: d, usage: 0x19, down: true, time: 0.3), into: &stats)
        XCTAssertEqual(stats.devices[d]?.total, 3, "every press counts")
        XCTAssertEqual(stats.devices[d]?.shortcuts, ["⌘V": 1], "but not the shortcut made in the excluded app")
    }

    func testComparisonsAreWholeSentences() {
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 660, locale: us), "2× the height of the Eiffel Tower")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 100, locale: us), "1.1× the height of the Statue of Liberty")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 50, locale: us), "2× the length of a blue whale")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 40, locale: us), "1.6× the length of a blue whale")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 660, locale: de), "2× the height of the Eiffel Tower")
        XCTAssertEqual(Insights.travelComparison(meters: 1000, locale: de), "2,5 laps of a 400 m track", "the number is German, the table is English in tests")
    }

    func testButtonAndGestureNamesForDisplay() {
        XCTAssertEqual(PointerRecorder.buttonTitle("left"), "Left button")
        XCTAssertEqual(PointerRecorder.buttonTitle("button 7"), "Button 7")
        XCTAssertEqual(PointerRecorder.gestureTitle("smart zoom"), "Smart zoom")
        XCTAssertEqual(PointerRecorder.gestureTitle("unknown"), "unknown")
    }

    func testTheMacBookKeyboardGetsAFriendlyName() {
        XCTAssertEqual(DeviceCatalog.displayName(vendorID: 0x05AC, productID: 0x0343, product: "Apple Internal Keyboard / Trackpad"),
                       "Built-in Keyboard & Trackpad")
    }
}
