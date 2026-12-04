import Foundation
import IOKit
import IOKit.hid

/// Wooting analog report, protocol V2 (usage page 0xFF53), per WootingKb/wooting-analog-sdk
/// `src/device.rs` (`WootingAnalogProtocolV2`): a 64-byte report of 16 four-byte entries
///   [0] matrix position: row = bits 5-7, column = bits 0-4
///   [1] key code (low byte)
///   [2] packed: bit 0 actuated, bits 2-5 key code namespace, bits 6-7 low two bits of the value
///   [3] value, high eight bits  -> 10-bit depth, 0...1023
/// Only keys with a non-zero value are meaningful.
public enum AnalogProtocol {
    public static let usagePage: UInt32 = 0xFF53

    public struct Entry: Equatable, Sendable {
        public let row: Int
        public let column: Int
        public let code: UInt16
        public let actuated: Bool
        /// 0...1 of full travel
        public let depth: Double
        public var position: Int { row << 5 | column }
    }

    public static func parse(_ report: [UInt8]) -> [Entry] {
        stride(from: 0, to: report.count - 3, by: 4).compactMap { i in
            let pos = report[i], key = report[i + 1], packed = report[i + 2], hi = report[i + 3]
            let raw = UInt16(hi) << 2 | UInt16((packed >> 6) & 0x03)
            guard raw > 0 else { return nil }
            return Entry(row: Int((pos >> 5) & 0x07), column: Int(pos & 0x1F),
                         code: UInt16((packed >> 2) & 0x0F) << 8 | UInt16(key),
                         actuated: packed & 0x01 != 0,
                         depth: min(Double(raw) / 1023, 1))
        }
    }
}

/// Follows each key from touch to release and reports the deepest point it reached.
public struct DepthTracker: Sendable {
    /// Ignore sensor noise below this depth.
    public static let floor = 0.05
    private var peaks: [Int: Double] = [:]

    public init() {}

    /// True when no key is part-way down.
    public var isIdle: Bool { peaks.isEmpty }

    /// Feed one report; returns the peak depths of presses that just ended.
    public mutating func feed(_ entries: [AnalogProtocol.Entry]) -> [Double] {
        var nowDown: [Int: Double] = [:]
        for e in entries where e.depth >= Self.floor { nowDown[e.position] = max(nowDown[e.position] ?? 0, e.depth) }
        var ended: [Double] = []
        for (pos, peak) in peaks where nowDown[pos] == nil { ended.append(peak) }
        for pos in peaks.keys where nowDown[pos] == nil { peaks[pos] = nil }
        for (pos, d) in nowDown { peaks[pos] = max(peaks[pos] ?? 0, d) }
        return ended
    }

    /// No report for a while means every key is up.
    public mutating func releaseAll() -> [Double] {
        defer { peaks.removeAll() }
        return Array(peaks.values)
    }

    public static func bucket(_ depth: Double) -> Int { min(Int(depth * 20), 19) }
}

/// Reads the analog interface of one Wooting keyboard on its own thread and reports
/// finished presses' peak depth. Reports arrive only while keys are down, so it is idle otherwise.
public final class AnalogMonitor {
    public let deviceID: String
    private let interfaceID: UInt64
    private var thread: Thread?
    private var running = false
    /// Called on the main queue with peak depths (0...1) of finished presses.
    public var onPresses: (([Double]) -> Void)?

    public init(deviceID: String, interfaceID: UInt64) {
        self.deviceID = deviceID
        self.interfaceID = interfaceID
    }

    public func start() {
        guard !running else { return }
        running = true
        let t = Thread { [weak self] in self?.loop() }
        t.name = "keycord.analog"
        t.qualityOfService = .utility
        thread = t
        t.start()
    }

    public func stop() { running = false }

    private func loop() {
        guard let channel = try? HIDChannel(registryEntryID: interfaceID) else { running = false; return }
        var tracker = DepthTracker()
        var pending: [Double] = []
        var lastFlush = Date()
        while running {
            // While keys are down, a short gap means "released"; at rest, sleep long.
            if let r = try? channel.receive(timeout: tracker.isIdle ? 5 : 0.25) {
                pending += tracker.feed(AnalogProtocol.parse(r))
            } else {
                pending += tracker.releaseAll()
            }
            // Batch to the main thread at most twice a second.
            if !pending.isEmpty, tracker.isIdle || Date().timeIntervalSince(lastFlush) > 0.5 {
                let batch = pending
                pending.removeAll()
                lastFlush = Date()
                DispatchQueue.main.async { [weak self] in self?.onPresses?(batch) }
            }
        }
    }
}
