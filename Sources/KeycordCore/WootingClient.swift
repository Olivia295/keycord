import Foundation
import IOKit.hid

/// Talks to a Wooting keyboard's config interface (usage page 0xFF55 or 0x1337).
/// Blocking: call from a background queue.
public final class WootingClient {
    public let channel: HIDChannel
    public let multiReport: Bool

    public init(configInterfaceID: UInt64, multiReport: Bool) throws {
        channel = try HIDChannel(registryEntryID: configInterfaceID)
        self.multiReport = multiReport
    }

    /// Send a command and return the raw response report.
    @discardableResult
    public func transact(_ command: WootingProtocol.Command, p3: UInt8 = 0, timeout: TimeInterval = 1.0) throws -> [UInt8] {
        channel.drain()
        try channel.send(WootingProtocol.featureReport(command, multiReport: multiReport, p3: p3), type: kIOHIDReportTypeFeature)
        let o = multiReport ? 1 : 0
        return try channel.receive(timeout: timeout) { r in
            r.count > o + 2 && r[o + 2] == command.rawValue
        }
    }

    public func currentProfile() throws -> Int {
        let r = try transact(.getCurrentProfileIndex)
        return try WootingProtocol.profileIndex(from: r, multiReport: multiReport)
    }

    /// Switch profile the way Wootility does: ACTIVATE_PROFILE, short pause, RELOAD_PROFILE.
    /// Then read back the active index and return it.
    public func activateProfile(_ index: Int, settle: TimeInterval = 0.05) throws -> Int {
        precondition((0..<WootingProtocol.profileCount).contains(index))
        try transact(.activateProfile, p3: UInt8(index))
        Thread.sleep(forTimeInterval: settle)
        try transact(.reloadProfile, p3: UInt8(index))
        Thread.sleep(forTimeInterval: settle)
        return try currentProfile()
    }
}
