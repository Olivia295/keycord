import XCTest
@testable import KeycordCore

final class StatsRemapTests: XCTestCase {
    func testRecordAndTopKeys() {
        var s = KeyStats()
        let day = Date(timeIntervalSince1970: 1_790_000_000)
        for u: UInt16 in [0x04, 0x04, 0x2C, 0x04, 0x2C, 0x16] { s.record(device: "kb", usage: u, at: day) }
        let d = s.devices["kb"]!
        XCTAssertEqual(d.total, 6)
        XCTAssertEqual(d.topKeys(2).map(\.usage), [0x04, 0x2C])
        XCTAssertEqual(d.today(day), 6)
        XCTAssertEqual(d.history(days: 3, now: day).map(\.count), [0, 0, 6])
        s.reset(device: "kb")
        XCTAssertNil(s.devices["kb"])
    }

    func testStatsRoundTripCodable() throws {
        var s = KeyStats()
        s.record(device: "kb", usage: 0x29)
        let back = try JSONDecoder().decode(KeyStats.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back, s)
    }

    func testDuplicateFilterDropsSameKeyFromSecondInterface() {
        var f = DuplicateFilter()
        XCTAssertTrue(f.accept(device: "kb", usage: 4, interface: 1, time: 0.000))
        XCTAssertFalse(f.accept(device: "kb", usage: 4, interface: 2, time: 0.002), "NKRO echo of the same press")
        XCTAssertTrue(f.accept(device: "kb", usage: 4, interface: 1, time: 0.003), "fast repeat on the same interface is real")
        XCTAssertTrue(f.accept(device: "kb", usage: 4, interface: 2, time: 0.100))
    }

    func testKeyLabels() {
        XCTAssertEqual(KeyNames.label(0x04), "A")
        XCTAssertEqual(KeyNames.label(0x1D), "Z")
        XCTAssertEqual(KeyNames.label(0x1E), "1")
        XCTAssertEqual(KeyNames.label(0x27), "0")
        XCTAssertEqual(KeyNames.label(0x3A), "F1")
        XCTAssertEqual(KeyNames.label(0x45), "F12")
        XCTAssertEqual(KeyNames.label(0x68), "F13")
        XCTAssertEqual(KeyNames.label(0x2C), "Space")
        XCTAssertFalse(KeyNames.isCountable(0x01))
        XCTAssertTrue(KeyNames.isCountable(0xE7))
    }

    func testHidutilCodesMatchAppleTN2450() {
        // Caps Lock 0x700000039 -> Escape 0x700000029 (Technical Note TN2450)
        XCTAssertEqual(Remap.hidutilCode(0x39), 0x700000039)
        XCTAssertEqual(Remap.setJSON([.capsToEscape]),
                       "{\"UserKeyMapping\":[{\"HIDKeyboardModifierMappingSrc\":30064771129,\"HIDKeyboardModifierMappingDst\":30064771113}]}")
        XCTAssertEqual(Remap.setJSON([]), "{\"UserKeyMapping\":[]}")
        XCTAssertEqual(Remap.mapping(for: [.swapCommandOption]).count, 4)
    }

    func testParseRealHidutilOutput() {
        // Captured from `hidutil property --matching ... --get UserKeyMapping` on the 80HE (two services).
        let out = """
        RegistryID  Key                   Value
        10061766e   UserKeyMapping   (
                {
                HIDKeyboardModifierMappingDst = 30064771113;
                HIDKeyboardModifierMappingSrc = 30064771129;
            }
        )
        10061765e   UserKeyMapping   (
                {
                HIDKeyboardModifierMappingDst = 30064771113;
                HIDKeyboardModifierMappingSrc = 30064771129;
            }
        )
        """
        let pairs = Remap.parseHidutilGet(out)
        XCTAssertEqual(pairs.count, 1)
        XCTAssertEqual(pairs.first?.0, 0x39)
        XCTAssertEqual(pairs.first?.1, 0x29)
        XCTAssertTrue(Remap.parseHidutilGet("RegistryID Key Value\n1 UserKeyMapping (null)").isEmpty)
    }

    func testProfileRules() {
        let r = ProfileRules(rules: [ProfileRule(bundleID: "com.valvesoftware.steam", appName: "Steam", profile: 2)], fallback: 0)
        XCTAssertEqual(r.target(for: "com.valvesoftware.steam"), 2)
        XCTAssertEqual(r.target(for: "com.apple.Safari"), 0)
        XCTAssertNil(ProfileRules().target(for: "x"))
    }

    func testVIAParsing() {
        XCTAssertEqual(VIAProtocol.request(.getKeyboardValue, [0x01]).prefix(3), [0x02, 0x01, 0x00])
        XCTAssertEqual(VIAProtocol.request(.getProtocolVersion).count, 32)
        XCTAssertEqual(VIAProtocol.protocolVersion([0x01, 0x00, 0x0C]), 12)
        XCTAssertEqual(VIAProtocol.uptimeMilliseconds([0x02, 0x01, 0x00, 0x01, 0x00, 0x00]), 65536)
        XCTAssertEqual(VIAProtocol.layerCount([0x11, 0x04]), 4)
        XCTAssertNil(VIAProtocol.protocolVersion([0xFF, 0, 0]), "id_unhandled")
    }
}
