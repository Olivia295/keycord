import XCTest
@testable import KeycordCore

final class PointerTests: XCTestCase {
    let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 10, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    let display = (name: "Built-in Retina Display", w: 1512, h: 982)
    func spot(_ x: Double, _ y: Double) -> ScreenSpot { ScreenSpot(name: display.name, width: display.w, height: display.h, x: x, y: y) }

    func testClicksScrollTravelAndGesturesAddUp() throws {
        var s = KeyStats(), rec = PointerRecorder()
        let t = date(2026, 11, 24, 14)
        rec.record(.click(button: 0, clickCount: 1, spot: spot(0.5, 0.5)), device: "m", at: t, app: ("com.apple.finder", "Finder"), into: &s, calendar: cal)
        rec.record(.click(button: 0, clickCount: 2, spot: spot(0.5, 0.5)), device: "m", at: t, app: ("com.apple.finder", "Finder"), into: &s, calendar: cal)
        rec.record(.click(button: 1, clickCount: 1, spot: spot(0.99, 0.0)), device: "m", at: t + 30, into: &s, calendar: cal)
        rec.record(.click(button: 3, clickCount: 1, spot: nil), device: "m", at: t + 61, into: &s, calendar: cal)
        rec.record(.move(mm: 1200), device: "m", at: t + 62, into: &s, calendar: cal)
        rec.record(.move(mm: 0), device: "m", at: t + 300, into: &s, calendar: cal)
        rec.record(.scroll(mm: 350.5), device: "m", at: t + 62, into: &s, calendar: cal)
        rec.record(.gesture(.pinch), device: "m", at: t + 62, into: &s, calendar: cal)
        let p = try XCTUnwrap(s.devices["m"]?.pointer)
        XCTAssertEqual(p.clicks, 4)
        XCTAssertEqual(p.buttons, ["left": 2, "right": 1, "back": 1])
        XCTAssertEqual(p.doubleClicks, 1)
        XCTAssertEqual(p.dailyClicks, ["2026-11-24": 4])
        XCTAssertEqual(p.punchCard[2 * 24 + 14], 4, "Tuesday 14:00")
        XCTAssertEqual(p.travelMM, 1200)
        XCTAssertEqual(p.scrollMM, 350.5)
        XCTAssertEqual(p.gestures, ["pinch": 1])
        XCTAssertEqual(p.apps, ["com.apple.finder": 2])
        XCTAssertEqual(s.devices["m"]?.appNames["com.apple.finder"], "Finder")
        XCTAssertEqual(p.activeMinutes["2026-11-24"], 2, "14:00 and 14:01; a zero move is not activity")
        let grid = try XCTUnwrap(p.screens[display.name])
        XCTAssertEqual(grid.cells.reduce(0, +), 3, "the click without a spot is counted but not placed")
        XCTAssertEqual(grid.count(column: 16, row: 10), 2)
        XCTAssertEqual(grid.count(column: ClickGrid.columns - 1, row: 0), 1)
        XCTAssertEqual(s.devices["m"]?.total, 0, "clicks are not key presses")
        XCTAssertTrue(s.devices["m"]!.hasActivity)
    }

    func testGridClampsEdgesAndKeepsAFixedSize() {
        var g = ClickGrid(width: 2560, height: 1440)
        g.add(x: 1.0, y: 1.0)
        g.add(x: -0.2, y: 3)
        g.add(x: 0.9999, y: 0)
        XCTAssertEqual(g.cells.count, ClickGrid.columns * ClickGrid.rows)
        XCTAssertEqual(g.count(column: ClickGrid.columns - 1, row: ClickGrid.rows - 1), 1)
        XCTAssertEqual(g.count(column: 0, row: ClickGrid.rows - 1), 1)
        XCTAssertEqual(g.count(column: ClickGrid.columns - 1, row: 0), 1)
    }

    func testEventsGoToTheDeviceWithHIDActivityNearby() {
        var a = PointerAttribution(window: 0.25)
        let trackpad = "05ac:0343:internal", mouse = "046d:b034:mx", other = "046d:c08b:g502"
        XCTAssertEqual(a.guess(at: 1.0, fallbacks: [trackpad]), trackpad, "no HID activity at all: the trackpad")
        a.activity(device: mouse, at: 10.00)
        XCTAssertEqual(a.guess(at: 10.05, fallbacks: [trackpad]), mouse)
        XCTAssertEqual(a.guess(at: 9.90, fallbacks: [trackpad]), mouse, "the screen event may arrive before the HID value")
        XCTAssertEqual(a.guess(at: 11.0, fallbacks: [trackpad]), trackpad, "mouse idle: the trackpad, which reports no HID")
        a.activity(device: other, at: 11.95)
        XCTAssertEqual(a.guess(at: 12.0, fallbacks: [trackpad]), other, "nearest in time wins")
        XCTAssertEqual(a.guess(at: 30, fallbacks: []), nil, "no trackpad and no activity: not counted (likely synthetic)")
        XCTAssertEqual(a.guess(at: 30, fallbacks: [mouse]), mouse, "a lone pointing device takes everything")
    }

    func testATrackpadThatReportsHIDIsNotAFallback() {
        var a = PointerAttribution()
        let magic = "004c:0265:mt", laptop = "05ac:0343:internal"
        a.activity(device: magic, at: 1)
        XCTAssertEqual(a.guess(at: 50, fallbacks: [magic, laptop]), laptop,
                       "the Magic Trackpad's events match by time, so an unmatched one came from the laptop")
    }

    func testEventsPostedByAMouseUtilityGoToTheLastUsedMouse() {
        // Logitech Options+ smooth scrolling: wheel turns arrive as scroll events posted by its
        // agent, with no wheel HID value. Seen on a real MX Master 3S.
        var a = PointerAttribution()
        let laptop = "05ac:0343:internal", mx = "046d:b034:mx", g502 = "046d:c08b:g502"
        a.activity(device: g502, at: 5)
        a.activity(device: mx, at: 20)
        XCTAssertEqual(a.guess(at: 60, fallbacks: [laptop], synthesized: true, mice: [mx, g502]), mx)
        XCTAssertEqual(a.guess(at: 60, fallbacks: [laptop], synthesized: false, mice: [mx, g502]), laptop,
                       "a system event with no HID activity nearby is the trackpad's")
        XCTAssertEqual(PointerAttribution().guess(at: 1, fallbacks: [laptop], synthesized: true, mice: [mx]), mx,
                       "the only mouse, even before it has moved")
        XCTAssertEqual(PointerAttribution().guess(at: 1, fallbacks: [laptop], synthesized: true, mice: []), laptop)
    }

    func testASenderIDNamesTheDeviceExactly() {
        // Field 87 on a real MacBook: the MX Master's AppleUserHIDEventService and the trackpad's
        // AppleMultitouchDevice, each below its own IOHIDDevice.
        var a = PointerAttribution()
        let laptop = "05ac:0343:internal", mx = "046d:b034:mx"
        a.senders = [0x10063bfa8: mx, 0x10063cc6d: laptop]
        a.activity(device: mx, at: 10)
        XCTAssertEqual(a.device(at: 10.01, origin: PointerOrigin(sender: 0x10063cc6d), fallbacks: [laptop]), laptop,
                       "the sender wins over a mouse that moved a moment ago")
        XCTAssertEqual(a.device(at: 50, origin: PointerOrigin(sender: 0x10063bfa8), fallbacks: [laptop]), mx,
                       "and over the trackpad fallback")
        XCTAssertEqual(a.device(at: 51, origin: PointerOrigin(sender: 0xDEAD), fallbacks: [laptop]), laptop,
                       "an unknown sender falls back to the old rules")
    }

    func testMomentumScrollingStaysWithTheTrackpad() {
        // Seen live: a two-finger flick on the trackpad, then a hand on the mouse while the page
        // still coasts. The coasting events used to follow the mouse's HID activity.
        var a = PointerAttribution()
        let laptop = "05ac:0343:internal", mx = "046d:b034:mx"
        a.senders = [0x10063cc6d: laptop, 0x10063bfa8: mx]
        XCTAssertEqual(a.device(at: 1.0, origin: PointerOrigin(sender: 0x10063cc6d), isScroll: true, fallbacks: [laptop]), laptop)
        a.activity(device: mx, at: 1.2)
        XCTAssertEqual(a.device(at: 1.25, origin: PointerOrigin(momentum: true), isScroll: true, fallbacks: [laptop]), laptop)
        XCTAssertEqual(a.device(at: 1.3, origin: PointerOrigin(synthesized: true), isScroll: true,
                                fallbacks: [laptop], mice: [mx]), mx, "Options+ smooth scrolling is still the mouse's")
    }

    func testPostedEventsGoToTheMouseLastSeenBySender() {
        var a = PointerAttribution()
        let laptop = "05ac:0343:internal", mx = "046d:b034:mx", g502 = "046d:c08b:g502"
        a.senders = [1: mx, 2: g502]
        _ = a.device(at: 5, origin: PointerOrigin(sender: 2), fallbacks: [laptop])
        _ = a.device(at: 9, origin: PointerOrigin(sender: 1), fallbacks: [laptop])
        XCTAssertEqual(a.device(at: 30, origin: PointerOrigin(synthesized: true), fallbacks: [laptop], mice: [mx, g502]), mx)
    }

    func testDuplicateInterfacesAreListedOnce() {
        let r = RawInterface(registryID: 7, vendorID: 0x046D, productID: 0xB034, product: "MX Master 3S", serial: "aa", usages: [.mouse, .pointer])
        XCTAssertEqual(DeviceGrouper.group([r, r]).first?.interfaces.count, 1)
    }

    func testInsightsAndComparisons() throws {
        var s = KeyStats(), rec = PointerRecorder()
        let now = date(2026, 11, 24, 18)
        for (i, b) in [0, 0, 0, 1, 2].enumerated() {
            rec.record(.click(button: b, clickCount: i == 1 ? 2 : 1, spot: nil), device: "m", at: date(2026, 11, 24, 9), into: &s, calendar: cal)
        }
        rec.record(.click(button: 0, clickCount: 1, spot: nil), device: "m", at: date(2026, 11, 23, 9), into: &s, calendar: cal)
        rec.record(.move(mm: 2_500_000), device: "m", at: now, into: &s, calendar: cal)
        let ins = PointerInsights(try XCTUnwrap(s.devices["m"]?.pointer), now: now, calendar: cal)
        XCTAssertEqual(ins.clicks, 6)
        XCTAssertEqual(ins.clicksToday, 5)
        XCTAssertEqual(ins.buttons.map(\.name), ["left", "right", "middle"])
        XCTAssertEqual(ins.doubleClickShare, 1.0 / 6, accuracy: 1e-9)
        XCTAssertEqual(ins.peakHour, 9)
        XCTAssertEqual(ins.currentStreak, 2)
        XCTAssertEqual(ins.travelMeters, 2500)
        // Pinned units and locale: "System" units and decimal marks follow the machine (CI runs in en_US).
        let us = Locale(identifier: "en_US")
        Format.units = .metric
        defer { Format.units = .system }
        XCTAssertEqual(Format.distance(meters: 2500, locale: us), "2.50 km")
        XCTAssertEqual(Format.distance(meters: 0.35, locale: us), "35 cm")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 660, locale: us), "2× the height of the Eiffel Tower")
        XCTAssertEqual(PointerInsights.scrollComparison(meters: 100, locale: us), "1.1× the height of the Statue of Liberty")
        XCTAssertNil(PointerInsights.scrollComparison(meters: 3, locale: us))
    }

    func testEncodedPointerStatsHoldOnlyAggregates() throws {
        var s = KeyStats(), rec = PointerRecorder()
        // A thousand clicks along a path must not grow the file with the path.
        for i in 0..<1000 {
            let x = Double(i) / 1000
            rec.record(.click(button: 0, clickCount: 1, spot: spot(x, x)), device: "m", at: date(2026, 11, 24, 10) + Double(i), into: &s, calendar: cal)
            rec.record(.move(mm: 3), device: "m", at: date(2026, 11, 24, 10) + Double(i), into: &s, calendar: cal)
        }
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as! [String: Any]
        let dev = (json["devices"] as! [String: Any])["m"] as! [String: Any]
        let p = dev["pointer"] as! [String: Any]
        let allowed: Set<String> = ["clicks", "buttons", "doubleClicks", "dailyClicks", "punchCard", "travelMM", "dailyTravelMM",
                                    "scrollMM", "dailyScrollMM", "gestures", "screens", "activeMinutes", "apps"]
        XCTAssertTrue(Set(p.keys).isSubset(of: allowed), "unexpected fields: \(Set(p.keys).subtracting(allowed))")
        XCTAssertEqual((p["punchCard"] as! [Int]).count, 168)
        let screens = p["screens"] as! [String: [String: Any]]
        XCTAssertEqual((screens[display.name]!["cells"] as! [Int]).count, ClickGrid.columns * ClickGrid.rows)
        XCTAssertLessThan(try JSONEncoder().encode(s).count, 4000, "fixed-size aggregates, not one entry per click")
    }

    func testOldStatsWithoutPointerStillLoad() throws {
        let v1 = #"{"devices":{"kb":{"total":3,"perKey":[4,3],"daily":{"2026-11-24":3}}}}"#
        let s = try JSONDecoder().decode(KeyStats.self, from: Data(v1.utf8))
        XCTAssertNil(s.devices["kb"]?.pointer)
        XCTAssertEqual(s.devices["kb"]?.total, 3)
        let partial = #"{"clicks":2}"#
        let p = try JSONDecoder().decode(PointerStats.self, from: Data(partial.utf8))
        XCTAssertEqual(p.clicks, 2)
        XCTAssertEqual(p.punchCard.count, 168)
    }

    func testPointerCSV() {
        var p = PointerStats()
        p.dailyClicks = ["2026-11-23": 10, "2026-11-24": 4]
        p.dailyTravelMM = ["2026-11-24": 12_345]
        p.dailyScrollMM = ["2026-11-22": 500]
        XCTAssertEqual(StatsExport.pointerDailyCSV(p),
                       "date,clicks,cursor_m,scroll_m\n2026-11-22,0,0.00,0.50\n2026-11-23,10,0.00,0.00\n2026-11-24,4,12.35,0.00\n")
    }

    func testKinds() {
        func kind(_ vid: Int, _ product: String, _ usages: Set<UsagePair>) -> DeviceKind {
            DeviceCatalog.kind(vendorID: vid, product: product, usages: usages)
        }
        XCTAssertEqual(kind(0x05AC, "Apple Internal Keyboard / Trackpad", [.keyboard, .mouse, .pointer]), .keyboard)
        XCTAssertEqual(kind(0x004C, "Magic Trackpad", [.mouse, .pointer]), .trackpad)
        XCTAssertEqual(kind(0x1234, "Precision Pad", [.touchpad]), .trackpad)
        XCTAssertEqual(kind(0x046D, "MX Master 3S", [.mouse, .pointer]), .mouse)
        XCTAssertEqual(kind(0x1234, "Thing", [.mouse]), .mouse, "pointer interfaces and no keyboard: a mouse")
        XCTAssertEqual(kind(0x046D, "USB Receiver", [.keyboard, .mouse]), .keyboard)
        XCTAssertTrue(DeviceKind.trackpad.countsByDefault)
        XCTAssertFalse(DeviceKind.securityKey.countsByDefault)
    }

    func testMiceAreGroupedEvenWithoutAKeyboardInterface() {
        let raws = [RawInterface(registryID: 1, vendorID: 0x046D, productID: 0xB034, product: "MX Master 3S", manufacturer: "Logitech",
                                 serial: "aa", transport: "Bluetooth Low Energy", usages: [.mouse, .pointer]),
                    RawInterface(registryID: 2, vendorID: 0x1234, productID: 0x1, product: "Raw thing", usages: [UsagePair(0xFF00, 0x01)])]
        let d = DeviceGrouper.group(raws)
        XCTAssertEqual(d.map(\.name), ["MX Master 3S"], "vendor-only devices are still left out")
        XCTAssertEqual(d.first?.kind, .mouse)
    }
}
