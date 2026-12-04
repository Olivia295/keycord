import Foundation
import IOKit.hid

/// VIA protocol over QMK raw HID (qmk_firmware quantum/via.h). Every message is 32 bytes,
/// sent as an output report without report ID; the keyboard echoes the command byte back.
public enum VIAProtocol {
    public static let reportSize = 32

    public enum Command: UInt8, Sendable {
        case getProtocolVersion = 0x01
        case getKeyboardValue = 0x02
        case dynamicKeymapGetLayerCount = 0x11
    }

    public enum KeyboardValue: UInt8, Sendable {
        case uptime = 0x01
        case firmwareVersion = 0x04
    }

    public static func request(_ command: Command, _ args: [UInt8] = []) -> [UInt8] {
        var r = [UInt8](repeating: 0, count: reportSize)
        r[0] = command.rawValue
        for (i, a) in args.prefix(reportSize - 1).enumerated() { r[i + 1] = a }
        return r
    }

    /// `id_get_protocol_version` -> [0x01, hi, lo]
    public static func protocolVersion(_ r: [UInt8]) -> Int? {
        guard r.count >= 3, r[0] == Command.getProtocolVersion.rawValue else { return nil }
        return Int(r[1]) << 8 | Int(r[2])
    }

    /// `id_get_keyboard_value, id_uptime` -> [0x02, 0x01, b3, b2, b1, b0] (milliseconds, big-endian)
    public static func uptimeMilliseconds(_ r: [UInt8]) -> UInt32? {
        guard r.count >= 6, r[0] == Command.getKeyboardValue.rawValue, r[1] == KeyboardValue.uptime.rawValue else { return nil }
        return UInt32(r[2]) << 24 | UInt32(r[3]) << 16 | UInt32(r[4]) << 8 | UInt32(r[5])
    }

    /// `id_dynamic_keymap_get_layer_count` -> [0x11, count]
    public static func layerCount(_ r: [UInt8]) -> Int? {
        guard r.count >= 2, r[0] == Command.dynamicKeymapGetLayerCount.rawValue else { return nil }
        return Int(r[1])
    }
}

public struct VIAInfo: Equatable, Sendable {
    public var protocolVersion: Int
    public var layers: Int?
    public var uptime: TimeInterval?

    public init(protocolVersion: Int, layers: Int? = nil, uptime: TimeInterval? = nil) {
        self.protocolVersion = protocolVersion; self.layers = layers; self.uptime = uptime
    }
}

/// Blocking client for a VIA-enabled keyboard. Call from a background queue.
public final class VIAClient {
    let channel: HIDChannel

    public init(rawHIDInterfaceID: UInt64) throws {
        channel = try HIDChannel(registryEntryID: rawHIDInterfaceID)
    }

    func transact(_ req: [UInt8]) throws -> [UInt8] {
        channel.drain()
        try channel.send([0] + req, type: kIOHIDReportTypeOutput)
        return try channel.receive(timeout: 0.5) { $0.first == req[0] }
    }

    public func info() throws -> VIAInfo {
        guard let v = VIAProtocol.protocolVersion(try transact(VIAProtocol.request(.getProtocolVersion))) else {
            throw HIDError.notFound("not a VIA keyboard")
        }
        let layers: Int? = (try? transact(VIAProtocol.request(.dynamicKeymapGetLayerCount))).flatMap(VIAProtocol.layerCount)
        let upMS: UInt32? = (try? transact(VIAProtocol.request(.getKeyboardValue, [VIAProtocol.KeyboardValue.uptime.rawValue])))
            .flatMap(VIAProtocol.uptimeMilliseconds)
        return VIAInfo(protocolVersion: v, layers: layers, uptime: upMS.map { TimeInterval($0) / 1000 })
    }
}
