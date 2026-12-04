import XCTest
@testable import KeycordCore

/// Byte fixtures captured from a real Wooting 80HE (31E3:1402, firmware 2.50).
final class WootingProtocolTests: XCTestCase {
    func bytes(_ s: String) -> [UInt8] { s.split(separator: " ").map { UInt8($0, radix: 16)! } + Array(repeating: 0, count: 8) }

    func testFeatureReportMatchesRGBSDKLayout() {
        // wooting_usb_send_feature_buff: [reportID, magic, 0xDA, cmd, p3, p2, p1, p0]
        XCTAssertEqual(WootingProtocol.featureReport(.getCurrentProfileIndex, multiReport: true),
                       [0x01, 0xD1, 0xDA, 0x0B, 0, 0, 0, 0])
        XCTAssertEqual(WootingProtocol.featureReport(.getCurrentProfileIndex, multiReport: false),
                       [0x00, 0xD0, 0xDA, 0x0B, 0, 0, 0, 0])
    }

    func testActivateProfilePutsIndexInParameter3() {
        // Profile switcher: wooting_usb_send_feature(ACTIVATE_PROFILE, 0, 0, 0, profile_index)
        XCTAssertEqual(WootingProtocol.activateProfile(2, multiReport: true), [0x01, 0xD1, 0xDA, 23, 2, 0, 0, 0])
        XCTAssertEqual(WootingProtocol.reloadProfile(2, multiReport: true), [0x01, 0xD1, 0xDA, 7, 2, 0, 0, 0])
    }

    func testProfileIndexFromRealResponses() throws {
        XCTAssertEqual(try WootingProtocol.profileIndex(from: bytes("01 D1 DA 0B 88 01 00 00"), multiReport: true), 0)
        XCTAssertEqual(try WootingProtocol.profileIndex(from: bytes("01 D1 DA 0B 88 01 00 01"), multiReport: true), 1)
    }

    func testSerialResponseLengthIsSixteenBitLittleEndian() throws {
        let r = try WootingProtocol.parse(bytes("01 D1 DA 03 88 0B 00 02 00 18 24 08 00 01 00 D2 11 00"),
                                          expecting: .getSerial, multiReport: true)
        XCTAssertEqual(r.status, 0x88)
        XCTAssertEqual(r.payload.count, 11)
        XCTAssertEqual(r.payload.first, 0x02)
        // Serial "...H04562": 0x11D2 = 4562, little-endian at the end of the payload.
        XCTAssertEqual(Int(r.payload[8]) | Int(r.payload[9]) << 8, 4562)
    }

    func testRejectsWrongCommandAndMagic() {
        XCTAssertThrowsError(try WootingProtocol.profileIndex(from: bytes("01 D1 DA 03 88 01 00 00"), multiReport: true))
        XCTAssertThrowsError(try WootingProtocol.profileIndex(from: bytes("01 D0 DA 0B 88 01 00 00"), multiReport: true))
        XCTAssertThrowsError(try WootingProtocol.profileIndex(from: [0x01, 0xD1], multiReport: true))
    }
}
