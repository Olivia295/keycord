import XCTest
@testable import KeycordCore

final class StatsV2Tests: XCTestCase {
    var cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }

    // MARK: Migration

    func testLoadsV1FileUnchanged() throws {
        // Same shape as the v1 stats.json on disk: perKey as flat [usage, count, ...], firstSeen as seconds.
        let v1 = #"{"devices":{"31e3:1402:SER":{"firstSeen":785000000.5,"perKey":[42,16,27,5,4,166],"daily":{"2026-11-24":187},"total":187}}}"#
        let s = try JSONDecoder().decode(KeyStats.self, from: Data(v1.utf8))
        let d = try XCTUnwrap(s.devices["31e3:1402:SER"])
        XCTAssertEqual(d.total, 187)
        XCTAssertEqual(d.perKey[42], 16)
        XCTAssertEqual(d.perKey[4], 166)
        XCTAssertEqual(d.daily["2026-11-24"], 187)
        XCTAssertEqual(d.punchCard.count, 168)
        XCTAssertEqual(d.wpmBuckets.count, 20)
        XCTAssertTrue(d.shortcuts.isEmpty)
        // And it survives a v2 round trip.
        XCTAssertEqual(try JSONDecoder().decode(KeyStats.self, from: JSONEncoder().encode(s)), s)
    }

    // MARK: Privacy

    func testEncodedStatsHoldOnlyAggregates() throws {
        var stats = KeyStats()
        var rec = StatsRecorder()
        var t = 0.0
        let secret = "correct horse battery staple"
        for ch in secret {
            let u: UInt16 = ch == " " ? 0x2C : 0x04 + UInt16(ch.asciiValue! - 97)
            rec.handle(KeyEvent(device: "kb", usage: u, down: true, time: t, date: date(2026, 11, 24), appBundleID: "com.apple.Notes", appName: "Notes", profile: 1), into: &stats, calendar: cal)
            rec.handle(KeyEvent(device: "kb", usage: u, down: false, time: t + 0.05, date: date(2026, 11, 24)), into: &stats, calendar: cal)
            t += 0.15
        }
        rec.flush(now: t + 10, into: &stats, calendar: cal)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(stats)) as! [String: Any]
        let dev = (json["devices"] as! [String: Any])["kb"] as! [String: Any]
        let allowed: Set<String> = ["total", "perKey", "daily", "firstSeen", "punchCard", "activeMinutes", "shortcuts",
                                    "apps", "appNames", "profiles", "wpmBuckets", "bestWPM", "depthBuckets"]
        XCTAssertTrue(Set(dev.keys).isSubset(of: allowed), "unexpected fields: \(Set(dev.keys).subtracting(allowed))")
        // Fixed-size histograms only; nothing grows with the number of presses.
        XCTAssertEqual((dev["punchCard"] as! [Int]).count, 168)
        XCTAssertEqual((dev["wpmBuckets"] as! [Int]).count, 20)
        XCTAssertEqual((dev["depthBuckets"] as! [Int]).count, 20)
        // perKey has one pair per distinct key, not one entry per press.
        XCTAssertEqual((dev["perKey"] as! [Int]).count, Set(secret).count * 2)
        // The only strings stored are dictionary keys (days, apps, shortcuts) and app names.
        let text = String(decoding: try JSONEncoder().encode(stats), as: UTF8.self)
        XCTAssertFalse(text.contains("horse"))
        XCTAssertFalse(text.contains("correct"))
    }

    // MARK: Recorder

    func testShortcutsAreCountedSeparatelyFromTyping() {
        var stats = KeyStats(); var rec = StatsRecorder()
        func ev(_ u: UInt16, _ down: Bool, _ t: Double) { rec.handle(KeyEvent(device: "kb", usage: u, down: down, time: t, date: date(2026, 11, 24)), into: &stats, calendar: cal) }
        ev(0xE3, true, 0)          // ⌘ down
        ev(0x06, true, 0.1)        // C
        ev(0x06, false, 0.2)
        ev(0x19, true, 0.3)        // V
        ev(0x19, false, 0.4)
        ev(0xE1, true, 0.5)        // ⇧ (still holding ⌘)
        ev(0x1D, true, 0.6)        // Z
        ev(0xE1, false, 0.7); ev(0xE3, false, 0.8)
        ev(0x06, true, 0.9)        // plain C, no shortcut
        let s = stats.devices["kb"]!
        XCTAssertEqual(s.shortcuts, ["⌘C": 1, "⌘V": 1, "⇧⌘Z": 1])
        XCTAssertEqual(s.total, 6, "modifiers count as presses too: ⌘ C V ⇧ Z C")
        XCTAssertEqual(s.perKey[0x06], 2)
    }

    func testShiftAloneIsNotAShortcut() {
        XCTAssertNil(StatsRecorder.shortcutLabel(held: [0xE1], usage: 0x04))
        XCTAssertEqual(StatsRecorder.shortcutLabel(held: [0xE4, 0xE6, 0xE5, 0xE7], usage: 0x2C), "⌃⌥⇧⌘Space")
    }

    func testActiveMinutesAndPunchCard() {
        var stats = KeyStats(); var rec = StatsRecorder()
        // Tue 2026-11-24: 3 presses in 10:05, 2 in 10:06, 1 in 14:30
        let times = [date(2026, 11, 24, 10, 5, 1), date(2026, 11, 24, 10, 5, 20), date(2026, 11, 24, 10, 5, 59),
                     date(2026, 11, 24, 10, 6, 0), date(2026, 11, 24, 10, 6, 30), date(2026, 11, 24, 14, 30)]
        for (i, d) in times.enumerated() { rec.handle(KeyEvent(device: "kb", usage: 0x04, down: true, time: Double(i) * 10, date: d), into: &stats, calendar: cal) }
        let s = stats.devices["kb"]!
        XCTAssertEqual(s.activeMinutes["2026-11-24"], 3)
        // Tuesday = weekday 3 -> index (3-1)*24 + hour
        XCTAssertEqual(s.punchCard[2 * 24 + 10], 5)
        XCTAssertEqual(s.punchCard[2 * 24 + 14], 1)
        XCTAssertEqual(s.punchCard.reduce(0, +), 6)
    }

    func testTypingBurstWPM() {
        var stats = KeyStats(); var rec = StatsRecorder()
        // 60 characters evenly over 12 s = (60/5) words / 0.2 min = 60 WPM
        for i in 0..<60 {
            let t = Double(i) * (12.0 / 59.0)
            rec.handle(KeyEvent(device: "kb", usage: 0x04 + UInt16(i % 26), down: true, time: t, date: date(2026, 11, 24)), into: &stats, calendar: cal)
        }
        rec.flush(now: 12 + 2.5, into: &stats, calendar: cal)
        let s = stats.devices["kb"]!
        XCTAssertEqual(s.bestWPM["2026-11-24"], 60)
        XCTAssertEqual(s.wpmBuckets[6], 1)
        XCTAssertEqual(StatsRecorder.wpm(chars: 10, seconds: 10), nil, "too short to rate")
    }

    func testAppsAndProfiles() {
        var stats = KeyStats(); var rec = StatsRecorder()
        for (i, app) in ["com.apple.dt.Xcode", "com.apple.dt.Xcode", "com.tinyspeck.slackmacgap"].enumerated() {
            rec.handle(KeyEvent(device: "kb", usage: 0x04, down: true, time: Double(i), date: date(2026, 11, 24),
                                appBundleID: app, appName: app.contains("Xcode") ? "Xcode" : "Slack", profile: i == 2 ? 2 : 0), into: &stats, calendar: cal)
        }
        let ins = Insights(stats.devices["kb"]!, now: date(2026, 11, 24), calendar: cal)
        XCTAssertEqual(ins.topApps.map(\.name), ["Xcode", "Slack"])
        XCTAssertEqual(ins.profileShares.map(\.profile), [0, 2])
        XCTAssertEqual(ins.profileShares.map(\.count), [2, 1])
    }

    // MARK: Ergonomics

    func testHomeRowCostsNoTravel() {
        for u: UInt16 in [0x04, 0x16, 0x07, 0x09, 0x0D, 0x0E, 0x0F, 0x33, 0x2C] {
            XCTAssertEqual(Ergonomics.travelMM(for: u), 0, accuracy: 1e-9, KeyNames.label(u))
        }
    }

    func testTravelForQFromA() {
        // Q centre (2.0, 2.5), A centre (2.25, 3.5): sqrt(0.25² + 1²) = 1.0308u; there and back × 19.05 mm
        XCTAssertEqual(Ergonomics.travelMM(for: 0x14), 2 * (0.0625 + 1).squareRoot() * 19.05, accuracy: 0.001)
    }

    func testHandsFingersAndRows() {
        // "asdf" x10 (left home), "jkl;" x5 (right home), space x4, Q x6 (left top)
        var perKey: [UInt16: Int] = [:]
        for u: UInt16 in [0x04, 0x16, 0x07, 0x09] { perKey[u] = 10 }
        for u: UInt16 in [0x0D, 0x0E, 0x0F, 0x33] { perKey[u] = 5 }
        perKey[0x2C] = 4; perKey[0x14] = 6
        let l = Ergonomics.load(perKey: perKey)
        XCTAssertEqual(l.left, 46)
        XCTAssertEqual(l.right, 20)
        XCTAssertEqual(l.leftShare, 46.0 / 66.0, accuracy: 1e-9)
        XCTAssertEqual(l.fingers[.leftPinky], 16)
        XCTAssertEqual(l.fingers[.leftThumb], 2)
        XCTAssertEqual(l.rows[.home], 60)
        XCTAssertEqual(l.homeRowShare, 60.0 / 70.0, accuracy: 1e-9, "home 60 of 70 modelled presses (space counts on the thumb row)")
        XCTAssertEqual(l.travelMeters, 6 * Ergonomics.travelMM(for: 0x14) / 1000, accuracy: 1e-9)
    }

    func testEveryLayoutKeyHasAFinger() {
        // The space bar is shared by both thumbs, so it has no single finger.
        for row in KeyboardLayout.rows { for k in row where k.usage != 0x2C { XCTAssertNotNil(Ergonomics.finger(for: k.usage), k.label) } }
        XCTAssertNil(Ergonomics.finger(for: 0x2C))
    }

    // MARK: Insights

    func testStreaksAndBestDay() {
        var s = DeviceStats()
        s.daily = ["2026-11-20": 50, "2026-11-21": 80, "2026-11-22": 10, "2026-11-23": 300, "2026-11-24": 5,
                   "2026-11-10": 1, "2026-11-11": 1]
        var ins = Insights(s, now: date(2026, 11, 24), calendar: cal)
        XCTAssertEqual(ins.currentStreak, 5)
        XCTAssertEqual(ins.longestStreak, 5)
        XCTAssertEqual(ins.bestDay?.day, "2026-11-23")
        // Nothing typed yet today: the streak still counts up to yesterday.
        s.daily["2026-11-24"] = nil
        ins = Insights(s, now: date(2026, 11, 24), calendar: cal)
        XCTAssertEqual(ins.currentStreak, 4)
        // A missed day breaks it.
        ins = Insights(s, now: date(2026, 11, 26), calendar: cal)
        XCTAssertEqual(ins.currentStreak, 0)
        XCTAssertEqual(ins.longestStreak, 4)
    }

    func testPeakHourCorrectionAndDepth() {
        var s = DeviceStats()
        s.total = 200
        s.perKey = [0x2A: 18, 0x4C: 2, 0x04: 180]
        s.punchCard[1 * 24 + 21] = 120   // Monday 21:00
        s.punchCard[3 * 24 + 9] = 80     // Wednesday 09:00
        s.depthBuckets[19] = 3; s.depthBuckets[9] = 1   // 3 bottom-outs, one ~47.5%
        let ins = Insights(s, now: date(2026, 11, 24), calendar: cal)
        XCTAssertEqual(ins.peakHour, 21)
        XCTAssertEqual(ins.peakWeekday, 1)
        XCTAssertEqual(ins.correctionRate, 0.1, accuracy: 1e-9)
        XCTAssertEqual(ins.bottomOutRate!, 0.75, accuracy: 1e-9)
        XCTAssertEqual(ins.averageDepth!, (3 * 0.975 + 0.475) / 4, accuracy: 1e-9)
    }

    // MARK: Analog

    func testAnalogParseMatchesSDKBitLayout() {
        // Entry 1: row 2 col 5 -> pos 0b010_00101 = 0x45; key 0x07 (D); packed: actuated, ns 0, low bits 0b11 -> 0xC1; hi 0xFF -> 1023
        // Entry 2: row 3 col 1 -> 0x61; key 0x04; packed 0x40 (low bits 01, not actuated); hi 0x40 -> 256+1 = 257
        var r = [UInt8](repeating: 0, count: 64)
        r[0...3] = [0x45, 0x07, 0xC1, 0xFF]
        r[4...7] = [0x61, 0x04, 0x40, 0x40]
        let e = AnalogProtocol.parse(r)
        XCTAssertEqual(e.count, 2)
        XCTAssertEqual(e[0].row, 2); XCTAssertEqual(e[0].column, 5); XCTAssertEqual(e[0].code, 0x07)
        XCTAssertTrue(e[0].actuated); XCTAssertEqual(e[0].depth, 1.0)
        XCTAssertEqual(e[1].row, 3); XCTAssertEqual(e[1].column, 1); XCTAssertFalse(e[1].actuated)
        XCTAssertEqual(e[1].depth, 257.0 / 1023, accuracy: 1e-9)
    }

    func testDepthTrackerReportsPeakOnRelease() {
        func entry(_ pos: UInt8, _ depth: Double) -> AnalogProtocol.Entry {
            AnalogProtocol.Entry(row: Int(pos >> 5), column: Int(pos & 0x1F), code: 4, actuated: depth > 0.4, depth: depth)
        }
        var t = DepthTracker()
        XCTAssertEqual(t.feed([entry(1, 0.2)]), [])
        XCTAssertEqual(t.feed([entry(1, 0.9), entry(2, 0.3)]), [])
        XCTAssertEqual(t.feed([entry(1, 0.5), entry(2, 0.6)]), [])
        XCTAssertEqual(t.feed([entry(2, 0.1)]), [0.9], "key 1 released after peaking at 0.9")
        XCTAssertEqual(t.feed([entry(2, 0.02)]), [0.6], "below the noise floor counts as released")
        XCTAssertEqual(t.feed([entry(3, 0.7)]), [])
        XCTAssertEqual(t.releaseAll(), [0.7])
        XCTAssertEqual(DepthTracker.bucket(1.0), 19)
        XCTAssertEqual(DepthTracker.bucket(0.49), 9)
    }
}

final class TravelComparisonTests: XCTestCase {
    func testComparisons() {
        let us = Locale(identifier: "en_US")   // the decimal mark follows the locale
        XCTAssertNil(Insights.travelComparison(meters: 23.1, locale: us))
        XCTAssertEqual(Insights.travelComparison(meters: 47.54, locale: us), "2.0 tennis courts")
        XCTAssertEqual(Insights.travelComparison(meters: 210, locale: us), "2.0 football pitches")
        XCTAssertEqual(Insights.travelComparison(meters: 1000, locale: us), "2.5 laps of a 400 m track")
    }

    func testPointerHistoryMovesToTheLaptopsOwnTrackpad() {
        var stats = KeyStats()
        var combined = DeviceStats()
        combined.total = 120
        combined.firstSeen = Date(timeIntervalSince1970: 1_000)
        combined.appNames = ["com.apple.Safari": "Safari"]
        var pointer = PointerStats()
        pointer.clicks = 7
        pointer.travelMM = 2_500
        pointer.apps = ["com.apple.Safari": 7]
        combined.pointer = pointer
        stats.devices["k"] = combined

        XCTAssertTrue(stats.movePointerStats(from: "k", to: "k:trackpad"))
        XCTAssertNil(stats.devices["k"]?.pointer, "the keyboard keeps only its key counts")
        XCTAssertEqual(stats.devices["k"]?.total, 120)
        let trackpad = stats.devices["k:trackpad"]
        XCTAssertEqual(trackpad?.pointer, pointer)
        XCTAssertEqual(trackpad?.total, 0)
        XCTAssertEqual(trackpad?.firstSeen, combined.firstSeen)
        XCTAssertEqual(trackpad?.appNames["com.apple.Safari"], "Safari", "names for the trackpad's per-app clicks")

        XCTAssertFalse(stats.movePointerStats(from: "k", to: "k:trackpad"), "nothing left to move")
        XCTAssertFalse(stats.movePointerStats(from: "nothing", to: "x"))
        XCTAssertNil(stats.devices["x"])
    }

    func testPointerHistoryNeverOverwritesCountsAlreadyThere() {
        var stats = KeyStats()
        var a = DeviceStats(), b = DeviceStats()
        a.pointer = PointerStats(); a.pointer?.clicks = 3
        b.pointer = PointerStats(); b.pointer?.clicks = 9
        stats.devices = ["k": a, "k:trackpad": b]
        XCTAssertFalse(stats.movePointerStats(from: "k", to: "k:trackpad"))
        XCTAssertEqual(stats.devices["k:trackpad"]?.pointer?.clicks, 9)
        XCTAssertEqual(stats.devices["k"]?.pointer?.clicks, 3)
    }
}
