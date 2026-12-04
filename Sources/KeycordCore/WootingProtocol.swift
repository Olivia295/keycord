import Foundation

/// Wooting config protocol, as implemented by WootingKb/wooting-rgb-sdk
/// (`wooting_usb_send_feature_buff`) and the command IDs reverse-engineered
/// from Wootility (ShayBox/Wooting-Profile-Switcher, src/lib.rs).
///
/// Request: an 8-byte feature report
///   [0] report ID (1 on multi-report "v3" devices, 0 otherwise)
///   [1] magic 0xD1 (multi-report) / 0xD0
///   [2] magic 0xDA
///   [3] command ID
///   [4] parameter3  [5] parameter2  [6] parameter1  [7] parameter0
///
/// Response: an input report on the same interface
///   multi-report: [0] report ID, [1..2] magic, [3] command, [4] status, [5] length, ... data
public enum WootingProtocol {
    public static let commandSize = 8

    public enum Command: UInt8, Sendable {
        case getSerial = 3
        case reloadProfile = 7
        case getCurrentProfileIndex = 11
        case deviceConfig = 19
        case activateProfile = 23
        case refreshRGBColors = 29
        case resetAll = 32
    }

    /// Number of hardware profiles on current Wooting firmware (indices 0...3).
    public static let profileCount = 4

    public static func featureReport(
        _ command: Command,
        multiReport: Bool,
        p0: UInt8 = 0, p1: UInt8 = 0, p2: UInt8 = 0, p3: UInt8 = 0
    ) -> [UInt8] {
        [multiReport ? 1 : 0, multiReport ? 0xD1 : 0xD0, 0xDA, command.rawValue, p3, p2, p1, p0]
    }

    /// `ACTIVATE_PROFILE` and `RELOAD_PROFILE` pass the profile index as parameter3 (byte 4).
    public static func activateProfile(_ index: UInt8, multiReport: Bool) -> [UInt8] {
        featureReport(.activateProfile, multiReport: multiReport, p3: index)
    }

    public static func reloadProfile(_ index: UInt8, multiReport: Bool) -> [UInt8] {
        featureReport(.reloadProfile, multiReport: multiReport, p3: index)
    }

    public struct Response: Equatable, Sendable {
        public let command: UInt8
        public let status: UInt8
        public let payload: [UInt8]
    }

    public enum ParseError: Error, Equatable, CustomStringConvertible {
        case tooShort(Int)
        case badMagic(UInt8, UInt8)
        case wrongCommand(expected: UInt8, got: UInt8)

        public var description: String {
            switch self {
            case .tooShort(let n): return "response too short (\(n) bytes)"
            case .badMagic(let a, let b): return String(format: "bad magic 0x%02X%02X", a, b)
            case .wrongCommand(let e, let g): return "response for command \(g), expected \(e)"
            }
        }
    }

    /// Parse a response report. `multiReport` responses start with a report ID byte.
    public static func parse(_ bytes: [UInt8], expecting command: Command, multiReport: Bool) throws -> Response {
        let o = multiReport ? 1 : 0
        guard bytes.count >= o + 5 else { throw ParseError.tooShort(bytes.count) }
        let m0 = bytes[o], m1 = bytes[o + 1]
        let magicOK = multiReport ? (m0 == 0xD1 && m1 == 0xDA) : (m0 == 0xD0 && m1 == 0xDA)
        guard magicOK else { throw ParseError.badMagic(m0, m1) }
        let cmd = bytes[o + 2]
        guard cmd == command.rawValue else { throw ParseError.wrongCommand(expected: command.rawValue, got: cmd) }
        let status = bytes[o + 3]
        // Multi-report responses carry a 16-bit little-endian length; legacy ones a single byte.
        // Verified on a Wooting 80HE (fw 2.50): GET_SERIAL -> "01 D1 DA 03 88 0B 00 | 02 00 18 24 ..."
        // (length 0x000B, 11 payload bytes), matching the profile switcher's data offset of 7.
        let length: Int
        let dataStart: Int
        if multiReport {
            guard bytes.count >= o + 6 else { throw ParseError.tooShort(bytes.count) }
            length = Int(bytes[o + 4]) | Int(bytes[o + 5]) << 8
            dataStart = o + 6
        } else {
            length = Int(bytes[o + 4])
            dataStart = o + 5
        }
        let end = min(bytes.count, dataStart + length)
        let payload = dataStart < end ? Array(bytes[dataStart..<end]) : []
        return Response(command: cmd, status: status, payload: payload)
    }

    /// The active profile index is the first payload byte.
    public static func profileIndex(from bytes: [UInt8], multiReport: Bool) throws -> Int {
        let r = try parse(bytes, expecting: .getCurrentProfileIndex, multiReport: multiReport)
        guard let first = r.payload.first else { throw ParseError.tooShort(bytes.count) }
        return Int(first)
    }
}
