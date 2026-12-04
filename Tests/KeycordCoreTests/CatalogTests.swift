import XCTest
@testable import KeycordCore

final class CatalogTests: XCTestCase {
    /// Interfaces as reported by IOKit for the 80HE on this machine.
    let wooting: [RawInterface] = [
        RawInterface(registryID: 1, vendorID: 0x31E3, productID: 0x1402, product: "Wooting 80HE", serial: "A02B2436W08T00100S01H04562",
                     transport: "USB", locationID: 1114112, version: 0x250, usages: [UsagePair(0xFF00, 1)], maxInput: 8),
        RawInterface(registryID: 2, vendorID: 0x31E3, productID: 0x1402, product: "Wooting 80HE", serial: "A02B2436W08T00100S01H04562",
                     transport: "USB", locationID: 1114112, version: 0x250, usages: [.keyboard], maxInput: 28),
        RawInterface(registryID: 3, vendorID: 0x31E3, productID: 0x1402, product: "Wooting 80HE", serial: "A02B2436W08T00100S01H04562",
                     transport: "USB", locationID: 1114112, version: 0x250, usages: [.wootingConfigV3], maxInput: 2047, maxFeature: 8),
    ]

    func testGroupsWootingInterfacesIntoOneKeyboard() throws {
        let devices = DeviceGrouper.group(wooting)
        XCTAssertEqual(devices.count, 1)
        let d = try XCTUnwrap(devices.first)
        XCTAssertEqual(d.name, "Wooting 80HE")
        XCTAssertEqual(d.brand, "Wooting")
        XCTAssertEqual(d.transport, .usb)
        XCTAssertEqual(d.capabilities, [.wootingProfiles])
        XCTAssertEqual(d.wootingConfigInterface?.id, 3)
        XCTAssertEqual(d.wootingConfigInterface?.multiReport, true)
        XCTAssertEqual(d.keyboardInterfaceIDs, [2])
        XCTAssertEqual(d.firmwareString, "2.50")
        XCTAssertEqual(d.id, "31e3:1402:A02B2436W08T00100S01H04562")
    }

    func testWootingAltPIDsResolveToModel() {
        // Low nibble 0-2 is the gamepad-mode alternative PID.
        XCTAssertEqual(DeviceCatalog.wootingModel(productID: 0x1400), "Wooting 80HE")
        XCTAssertEqual(DeviceCatalog.wootingModel(productID: 0x1402), "Wooting 80HE")
        XCTAssertEqual(DeviceCatalog.wootingModel(productID: 0x1321), "Wooting 60HE+")
        XCTAssertNil(DeviceCatalog.wootingModel(productID: 0x9990))
    }

    func testTwoIdenticalKeyboardsStaySeparate() {
        let a = RawInterface(registryID: 10, vendorID: 0x3434, productID: 0x0A30, product: "Keychron Q3", transport: "USB", locationID: 0x100000, usages: [.keyboard])
        var b = a; b.registryID = 11; b.locationID = 0x200000
        let devices = DeviceGrouper.group([a, b])
        XCTAssertEqual(devices.count, 2)
        XCTAssertNotEqual(devices[0].id, devices[1].id)
    }

    func testVIAKeychronAndBluetoothBattery() throws {
        let q = [
            RawInterface(registryID: 20, vendorID: 0x3434, productID: 0x0A30, product: "Keychron Q3", transport: "USB", locationID: 7, usages: [.keyboard]),
            RawInterface(registryID: 21, vendorID: 0x3434, productID: 0x0A30, product: "Keychron Q3", transport: "USB", locationID: 7, usages: [.qmkRawHID]),
        ]
        let d = try XCTUnwrap(DeviceGrouper.group(q).first)
        XCTAssertEqual(d.brand, "Keychron")
        XCTAssertEqual(d.capabilities, [.via])
        XCTAssertEqual(d.viaInterface, 21)

        let bt = RawInterface(registryID: 30, vendorID: 0x004C, productID: 0x029C, product: "Magic Keyboard", manufacturer: "Apple Inc.",
                              serial: "aa-bb", transport: "Bluetooth", usages: [.keyboard], battery: 83)
        let m = try XCTUnwrap(DeviceGrouper.group([bt]).first)
        XCTAssertEqual(m.transport, .bluetooth)
        XCTAssertEqual(m.battery, 83)
        XCTAssertTrue(m.capabilities.contains(.battery))
        XCTAssertEqual(m.brand, "Apple", "0x004C is Apple's Bluetooth SIG company ID")
        XCTAssertEqual(DeviceCatalog.brand(vendorID: 0x1234, manufacturer: "Acme Corp", product: "Board"), "Acme Corp",
                       "unknown VID falls back to the manufacturer string")
    }

    func testDevicesWithoutKeysOrPointerAreDropped() {
        let mouse = RawInterface(registryID: 40, vendorID: 0x046D, productID: 0xC08B, product: "G502", transport: "USB", locationID: 9, usages: [UsagePair(1, 2)])
        XCTAssertEqual(DeviceGrouper.group([mouse]).first?.kind, .mouse, "mice are kept for click counting")
        let gamepad = RawInterface(registryID: 41, vendorID: 0x045E, productID: 0x0B13, product: "Xbox Wireless Controller", usages: [.gamepad])
        XCTAssertTrue(DeviceGrouper.group([gamepad]).isEmpty)
    }

    func testTransportMapping() {
        XCTAssertEqual(Transport.from(ioTransport: "SPI", product: "Apple Internal Keyboard / Trackpad", vendorID: 0x05AC, productID: 0x343), .builtIn)
        XCTAssertEqual(Transport.from(ioTransport: "USB", product: "USB Receiver", vendorID: 0x046D, productID: 0xC548), .receiver)
        XCTAssertEqual(Transport.from(ioTransport: "Bluetooth Low Energy", product: "MX Keys", vendorID: 0x046D, productID: 0xB35B), .bluetoothLE)
    }
}
