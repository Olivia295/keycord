import XCTest
@testable import KeycordCore

/// Every simulated keyboard, grouped together the way DeviceMonitor sees a busy desk.
final class SimulatedFleetTests: XCTestCase {
    struct Expect {
        let name: String
        let brand: String
        let transport: Transport
        var kind: DeviceKind = .keyboard
        var caps: Set<Capability> = []
        var battery: Int? = nil
    }

    /// Keyed by vid:pid as `KeyboardDevice.vidpid` prints it.
    let expected: [String: Expect] = [
        "31E3:1402": Expect(name: "Wooting 80HE", brand: "Wooting", transport: .usb, caps: [.wootingProfiles]),
        "31E3:1321": Expect(name: "Wooting 60HE+", brand: "Wooting", transport: .usb, caps: [.wootingProfiles]),
        "31E3:1100": Expect(name: "Wooting One", brand: "Wooting", transport: .usb, caps: [.wootingProfiles]),
        "3434:0121": Expect(name: "Keychron Q3", brand: "Keychron", transport: .usb, caps: [.via]),
        "3434:0310": Expect(name: "Keychron V1", brand: "Keychron", transport: .usb, caps: [.via]),
        "3297:1969": Expect(name: "Moonlander Mark I", brand: "ZSA", transport: .usb, caps: [.via]),
        "FFFE:0005": Expect(name: "MonsGeek M1", brand: "MonsGeek", transport: .usb, caps: [.via]),
        "05AC:024F": Expect(name: "Keychron K2", brand: "Keychron", transport: .bluetooth, caps: [.battery], battery: 41),
        "004C:029C": Expect(name: "Magic Keyboard with Touch ID", brand: "Apple", transport: .bluetooth, caps: [.battery], battery: 12),
        "046D:B35B": Expect(name: "MX Keys", brand: "Logitech", transport: .bluetoothLE, caps: [.battery], battery: 64),
        "046D:C548": Expect(name: "Logi Bolt Receiver", brand: "Logitech", transport: .receiver),
        "05AC:0267": Expect(name: "Magic Keyboard", brand: "Apple", transport: .usb),
        "04FE:0021": Expect(name: "HHKB Professional HYBRID Type-S", brand: "HHKB (PFU)", transport: .usb),
        "1532:0226": Expect(name: "Razer Huntsman Elite", brand: "Razer", transport: .usb),
        "1B1C:1B13": Expect(name: "Corsair K70 RGB Gaming Keyboard", brand: "Corsair", transport: .usb),
        "04D9:A0F8": Expect(name: "USB-HID Keyboard", brand: "Unbranded (Holtek chip)", transport: .usb),
        "1050:0407": Expect(name: "YubiKey OTP+FIDO+CCID", brand: "Yubico", transport: .usb, kind: .securityKey),
        "046D:C08B": Expect(name: "G502 HERO Gaming Mouse", brand: "Logitech", transport: .usb, kind: .mouse),
        "046D:B034": Expect(name: "MX Master 3S", brand: "Logitech", transport: .bluetoothLE, kind: .mouse, caps: [.battery], battery: 80),
        "004C:0265": Expect(name: "Magic Trackpad", brand: "Apple", transport: .bluetooth, kind: .trackpad, caps: [.battery], battery: 58),
        "004C:0269": Expect(name: "Magic Mouse", brand: "Apple", transport: .bluetooth, kind: .mouse, caps: [.battery], battery: 73),
        "05AC:0343": Expect(name: "Built-in Keyboard", brand: "Apple", transport: .builtIn),
        "05AC:0343/trackpad": Expect(name: "Built-in Trackpad", brand: "Apple", transport: .builtIn, kind: .trackpad),
    ]

    /// The laptop's keyboard and trackpad share vid:pid; the trackpad gets its own row in `expected`.
    func key(_ d: KeyboardDevice) -> String { d.id.hasSuffix(KeyboardDevice.trackpadSuffix) ? d.vidpid + "/trackpad" : d.vidpid }

    func testEveryDeviceIsRecognised() {
        // Interfaces arrive in any order from IOKit.
        var rng = SystemRandomNumberGenerator()
        let devices = DeviceGrouper.group(SimulatedDevices.interfaces.shuffled(using: &rng))
        XCTAssertEqual(devices.count, 24, "22 models, one of them twice, the laptop's keyboard and trackpad apart")
        XCTAssertEqual(Set(devices.map(\.id)).count, devices.count, "ids are unique")
        XCTAssertEqual(Set(devices.map(key)), Set(expected.keys))
        for d in devices {
            guard let e = expected[key(d)] else { continue }
            XCTAssertEqual(d.name, e.name, d.vidpid)
            XCTAssertEqual(d.brand, e.brand, d.vidpid)
            XCTAssertEqual(d.transport, e.transport, d.vidpid)
            XCTAssertEqual(d.kind, e.kind, d.vidpid)
            XCTAssertEqual(d.capabilities, e.caps, d.vidpid)
            XCTAssertEqual(d.battery, e.battery, d.vidpid)
        }
    }

    func testOrderPutsExternalKeyboardsFirstAndLookAlikesLast() {
        let devices = SimulatedDevices.devices
        let ranks = devices.map { d -> Int in
            switch d.kind {
            case .keyboard: return d.transport == .builtIn ? 1 : 0
            case .mouse, .trackpad: return 2
            case .securityKey: return 3
            }
        }
        XCTAssertEqual(ranks, ranks.sorted())
        XCTAssertEqual(devices.last(where: { $0.kind == .keyboard })?.transport, .builtIn)
    }

    func testIdenticalTwinsStaySeparate() {
        let twins = SimulatedDevices.devices.filter { $0.vidpid == "3434:0310" }
        XCTAssertEqual(twins.count, 2)
        XCTAssertNotEqual(twins[0].id, twins[1].id)
        XCTAssertTrue(twins.allSatisfy { $0.id.contains(":loc") }, "no serial, so the USB location tells them apart")
    }

    func testConfigInterfacesPerWootingGeneration() throws {
        let d = SimulatedDevices.devices
        let v3 = try XCTUnwrap(d.first { $0.vidpid == "31E3:1321" }?.wootingConfigInterface)
        XCTAssertTrue(v3.multiReport)
        let legacy = try XCTUnwrap(d.first { $0.vidpid == "31E3:1100" }?.wootingConfigInterface)
        XCTAssertFalse(legacy.multiReport, "the Wooting One speaks the legacy single-report protocol")
    }

    func testEverythingButSecurityKeysCountsByDefault() {
        let counted = SimulatedDevices.devices.filter { $0.kind.countsByDefault }.map(\.vidpid)
        XCTAssertFalse(counted.contains("1050:0407"), "a YubiKey types one-time passwords; never count them")
        XCTAssertTrue(counted.contains("046D:C08B"), "mice count clicks")
        XCTAssertTrue(counted.contains("004C:0265"))
        XCTAssertTrue(counted.contains("1532:0226"), "a keyboard with a macro mouse interface is still a keyboard")
        XCTAssertTrue(counted.contains("046D:C548"), "a receiver carries a keyboard")
    }

    func testBootAndNKROInterfacesCountOnce() throws {
        let razer = try XCTUnwrap(SimulatedDevices.devices.first { $0.vidpid == "1532:0226" })
        let kb = razer.keyboardInterfaceIDs.sorted()
        XCTAssertEqual(kb.count, 2)
        var filter = DuplicateFilter()
        XCTAssertTrue(filter.accept(device: razer.id, usage: 0x04, interface: kb[0], time: 1.000))
        XCTAssertFalse(filter.accept(device: razer.id, usage: 0x04, interface: kb[1], time: 1.003), "same press via NKRO")
        XCTAssertTrue(filter.accept(device: razer.id, usage: 0x04, interface: kb[0], time: 1.200), "next press")
    }

    func testBrandFromProductWhenVendorIDIsShared() {
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x05AC, manufacturer: nil, product: "Keychron K8"), "Keychron")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x05AC, manufacturer: "Apple Inc.", product: "Magic Keyboard"), "Apple")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0xFFFE, manufacturer: "Akko", product: "5108"), "Akko")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x0C45, manufacturer: nil, product: "RK61"), "Royal Kludge")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x0C45, manufacturer: nil, product: "Rkfoo"), "Unbranded (Microdia chip)")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x1234, manufacturer: nil, product: "Thing"), "Vendor 0x1234")
    }

    func testPointerInterfacesGroupWithTheirDevice() throws {
        let d = SimulatedDevices.devices
        let wooting = try XCTUnwrap(d.first { $0.vidpid == "31E3:1402" })
        XCTAssertEqual(wooting.kind, .keyboard, "a keyboard's mouse-keys interface does not make it a mouse")
        XCTAssertEqual(wooting.id, "31e3:1402:SIM80HE000001", "matching more interfaces must not change a device's id")
        XCTAssertFalse(try XCTUnwrap(d.first { $0.vidpid == "3434:0310" }).hasPointer)
    }

    func testLaptopKeyboardAndTrackpadAreSeparateDevices() throws {
        // One HID device with a keyboard interface and a trackpad interface, as a MacBook reports it.
        let laptop = DeviceGrouper.group(SimulatedDevices.interfaces.shuffled()).filter { $0.transport == .builtIn }
        XCTAssertEqual(laptop.map(\.kind), [.keyboard, .trackpad], "keyboard with the keyboards, trackpad with the pointers")
        let keyboard = laptop[0], trackpad = laptop[1]
        XCTAssertEqual(keyboard.id, "05ac:0343:SIMINTERNAL0001", "the keyboard keeps the id, and so its key counts")
        XCTAssertEqual(trackpad.id, keyboard.id + KeyboardDevice.trackpadSuffix)
        XCTAssertEqual(KeyboardDevice.combinedID(ofTrackpad: trackpad.id), keyboard.id)
        XCTAssertNil(KeyboardDevice.combinedID(ofTrackpad: keyboard.id))
        XCTAssertFalse(keyboard.hasPointer)
        XCTAssertEqual(keyboard.keyboardInterfaceIDs.count, 1)
        XCTAssertTrue(trackpad.hasPointer)
        XCTAssertTrue(trackpad.keyboardInterfaceIDs.isEmpty)
        XCTAssertEqual(Set(keyboard.interfaces.map(\.registryID)).intersection(trackpad.interfaces.map(\.registryID)), [])
        XCTAssertEqual(keyboard.symbol, "laptopcomputer")
        XCTAssertEqual(trackpad.symbol, DeviceKind.trackpad.symbol)
    }

    func testExternalKeyboardsWithAPointerInterfaceStayWhole() throws {
        let d = SimulatedDevices.devices
        for vidpid in ["31E3:1402", "1532:0226", "046D:C548"] {
            let matches = d.filter { $0.vidpid == vidpid }
            XCTAssertEqual(matches.count, 1, "\(vidpid): a mouse-keys or receiver interface is not a separate device")
            XCTAssertTrue(try XCTUnwrap(matches.first).hasPointer, vidpid)
        }
    }

    func testSimulatedIDsNeverMatchRealDevices() {
        XCTAssertTrue(SimulatedDevices.interfaces.allSatisfy { $0.registryID >> 40 == 0x7E })
    }
}

final class BatteryExportTests: XCTestCase {
    func testLowBatteryWarnsOnceUntilCharged() {
        var w = BatteryWatch(threshold: 15, rearm: 25)
        XCTAssertEqual(w.check(["a": 40, "b": 16]), [])
        XCTAssertEqual(w.check(["a": 40, "b": 15]), ["b"])
        XCTAssertEqual(w.check(["b": 16]), [], "wobbling around the threshold")
        XCTAssertEqual(w.check(["b": 14]), [])
        XCTAssertEqual(w.check(["b": 80]), [], "charged")
        XCTAssertEqual(w.check(["b": 12]), ["b"], "low again after a charge")
    }

    func testExportsHoldOnlyAggregates() throws {
        var s = KeyStats()
        let day = ISO8601DateFormatter().date(from: "2026-11-20T10:00:00Z")!
        for u: UInt16 in [0x04, 0x04, 0x05, 0x36] { s.record(device: "k", usage: u, at: day) }
        let d = try XCTUnwrap(s.devices["k"])
        let daily = StatsExport.dailyCSV(d).split(separator: "\n")
        XCTAssertEqual(daily.first, "date,presses")
        XCTAssertEqual(daily.count, 2)
        XCTAssertTrue(daily[1].hasSuffix(",4"))
        let keys = StatsExport.keysCSV(d).split(separator: "\n")
        XCTAssertEqual(keys[0], "key,usage,presses")
        XCTAssertEqual(keys[1], "A,0x04,2")
        XCTAssertTrue(keys.contains { $0.hasPrefix("\",\",0x36") }, "a comma key label is quoted")
        let json = try JSONSerialization.jsonObject(with: StatsExport.json(d)) as? [String: Any]
        XCTAssertEqual(json?["total"] as? Int, 4)
    }
}
