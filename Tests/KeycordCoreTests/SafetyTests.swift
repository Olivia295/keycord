import XCTest
@testable import KeycordCore

/// Counting must never stop without anyone noticing, and history must survive mistakes.
final class SafetyTests: XCTestCase {
    // MARK: Input watchdog

    func testDevicesNeverSeenOverHIDAreNotJudged() {
        var w = InputWatchdog()
        for i in 0..<5_000 { XCTAssertFalse(w.screenEvent(device: "trackpad", at: Double(i) * 0.016)) }
    }

    func testWorkingInputIsNeverReported() {
        var w = InputWatchdog()
        for i in 0..<10_000 {
            let t = Double(i) * 0.016
            if i % 3 == 0 { w.hid(device: "mouse", at: t) }
            XCTAssertFalse(w.screenEvent(device: "mouse", at: t))
        }
    }

    func testMomentumAfterAFlickIsNotAStall() {
        var w = InputWatchdog()
        w.hid(device: "tp", at: 0)
        for i in 0..<240 { XCTAssertFalse(w.screenEvent(device: "tp", at: 0.5 + Double(i) / 60)) }  // 4 s of momentum
        w.hid(device: "tp", at: 10)
        XCTAssertFalse(w.screenEvent(device: "tp", at: 10.01))
    }

    func testCursorMovingWithSilentHIDIsReported() {
        var w = InputWatchdog()
        w.hid(device: "mouse", at: 0)
        var reported: Double?
        for i in 0..<3_000 {
            let t = 1 + Double(i) * 0.016
            if w.screenEvent(device: "mouse", at: t) { reported = t; break }
        }
        let t = try! XCTUnwrap(reported)
        XCTAssertGreaterThanOrEqual(t, 31, "only after the window")
        XCTAssertLessThan(t, 33)
        w.restarted()
        XCTAssertFalse(w.screenEvent(device: "mouse", at: t + 0.1), "a restart starts the window again")
    }

    func testAFewStrayEventsAreNotAStall() {
        var w = InputWatchdog()
        w.hid(device: "mouse", at: 0)
        for i in 1...20 { XCTAssertFalse(w.screenEvent(device: "mouse", at: Double(i) * 10)) }
    }

    // MARK: Automatic backups

    func testBackupNamesAndPruning() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        let d = cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 9))!
        XCTAssertEqual(AutoBackup.fileName(for: d, calendar: cal), "Keycord 2026-12-17.json")
        XCTAssertEqual(AutoBackup.day(of: "Keycord 2026-12-17.json"), "2026-12-17")
        XCTAssertNil(AutoBackup.day(of: "notes.txt"))
        XCTAssertNil(AutoBackup.day(of: "Keycord 2026-12-17.json.tmp"))
        let files = (1...10).map { String(format: "Keycord 2026-12-%02d.json", $0) } + [".DS_Store", "mine.json"]
        XCTAssertEqual(Set(AutoBackup.expired(files.shuffled(), keep: 7)),
                       ["Keycord 2026-12-01.json", "Keycord 2026-12-02.json", "Keycord 2026-12-03.json"],
                       "the oldest go, other files stay")
        XCTAssertEqual(AutoBackup.expired(Array(files.prefix(5))), [])
        XCTAssertEqual(AutoBackup.newestFirst(files).first, "Keycord 2026-12-10.json")
    }

    // MARK: Forgetting an app

    func testForgettingAnAppRemovesItFromEveryPerAppList() {
        var stats = KeyStats()
        var a = DeviceStats()
        a.total = 50
        a.apps = ["com.tinyspeck.slackmacgap": 30, "com.apple.Safari": 20]
        a.appNames = ["com.tinyspeck.slackmacgap": "Slack", "com.apple.Safari": "Safari"]
        var b = DeviceStats()
        b.pointer = PointerStats()
        b.pointer?.clicks = 9
        b.pointer?.apps = ["com.tinyspeck.slackmacgap": 9]
        b.appNames = ["com.tinyspeck.slackmacgap": "Slack"]
        stats.devices = ["kb": a, "mouse": b]

        XCTAssertTrue(stats.forgetApp("com.tinyspeck.slackmacgap"))
        XCTAssertEqual(stats.devices["kb"]?.apps, ["com.apple.Safari": 20])
        XCTAssertEqual(stats.devices["kb"]?.appNames, ["com.apple.Safari": "Safari"])
        XCTAssertEqual(stats.devices["mouse"]?.pointer?.apps, [:])
        XCTAssertEqual(stats.devices["mouse"]?.appNames, [:])
        XCTAssertEqual(stats.devices["kb"]?.total, 50, "totals never knew the app")
        XCTAssertEqual(stats.devices["mouse"]?.pointer?.clicks, 9)
        XCTAssertFalse(stats.forgetApp("com.tinyspeck.slackmacgap"), "nothing left")
    }
}
