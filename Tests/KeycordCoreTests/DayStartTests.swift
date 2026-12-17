import XCTest
@testable import KeycordCore

/// "Day starts at": presses before that hour count toward the day before.
final class DayStartTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return c
    }()

    override func tearDown() { KeyStats.dayStartHour = 0 }

    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testMidnightByDefault() {
        XCTAssertEqual(KeyStats.dayKey(date(2026, 12, 17, 0, 30), calendar: cal), "2026-12-17")
        XCTAssertEqual(KeyStats.calendarDay(date(2026, 12, 17, 0, 30), calendar: cal), date(2026, 12, 17, 0))
    }

    func testLateNightCountsTowardTheDayBefore() {
        KeyStats.dayStartHour = 4
        XCTAssertEqual(KeyStats.dayKey(date(2026, 12, 17, 3, 59), calendar: cal), "2026-12-16")
        XCTAssertEqual(KeyStats.dayKey(date(2026, 12, 17, 4, 0), calendar: cal), "2026-12-17")
        XCTAssertEqual(KeyStats.dayKey(date(2027, 1, 1, 2, 0), calendar: cal), "2026-12-31", "across the year")
        XCTAssertEqual(KeyStats.calendarDay(date(2026, 12, 17, 3, 0), calendar: cal), date(2026, 12, 16, 0))
        XCTAssertEqual(KeyStats.dayKey(calendarDay: date(2026, 12, 17, 0), calendar: cal), "2026-12-17",
                       "walking through calendar days ignores the start hour")
    }

    func testDaylightSavingNights() {
        KeyStats.dayStartHour = 4
        // 29 March 2026: Berlin skips 02:00–03:00. 03:30 is still the night of the 28th, 04:30 the 29th.
        XCTAssertEqual(KeyStats.dayKey(date(2026, 3, 29, 3, 30), calendar: cal), "2026-03-28")
        XCTAssertEqual(KeyStats.dayKey(date(2026, 3, 29, 4, 30), calendar: cal), "2026-03-29")
        // 25 October 2026: 02:00–03:00 happens twice.
        XCTAssertEqual(KeyStats.dayKey(date(2026, 10, 25, 2, 30), calendar: cal), "2026-10-24")
        XCTAssertEqual(KeyStats.dayKey(date(2026, 10, 25, 5, 0), calendar: cal), "2026-10-25")
    }

    func testHistoryAndTodayFollowTheStartHour() {
        KeyStats.dayStartHour = 4
        var s = KeyStats()
        s.record(device: "k", usage: 4, at: date(2026, 12, 16, 23, 0), calendar: cal)
        s.record(device: "k", usage: 4, at: date(2026, 12, 17, 2, 0), calendar: cal)
        s.record(device: "k", usage: 4, at: date(2026, 12, 17, 9, 0), calendar: cal)
        let k = s.devices["k"]!
        XCTAssertEqual(k.daily, ["2026-12-16": 2, "2026-12-17": 1])
        let night = date(2026, 12, 17, 3, 0)
        XCTAssertEqual(k.today(night, calendar: cal), 2, "at 3 a.m. it is still the 16th")
        let h = k.history(days: 2, now: night, calendar: cal)
        XCTAssertEqual(h.map(\.count), [0, 2])
        XCTAssertEqual(h.last?.day, date(2026, 12, 16, 0))
    }
}
