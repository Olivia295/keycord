import Foundation
import IOKit
import IOKit.hid

public enum HIDError: Error, CustomStringConvertible {
    case createFailed
    case openFailed(IOReturn)
    case sendFailed(IOReturn)
    case timeout
    case notFound(String)

    public var description: String {
        switch self {
        case .createFailed: return "could not create HID device"
        case .openFailed(let r): return String(format: "open failed (0x%08X)%@", r, r == kIOReturnNotPermitted ? " – permission denied" : "")
        case .sendFailed(let r): return String(format: "send failed (0x%08X)", r)
        case .timeout: return "no response from device"
        case .notFound(let s): return s
        }
    }
}

/// A short-lived, request/response channel to one HID interface.
///
/// It creates its own `IOHIDDevice` from the registry entry, so it is independent of the
/// `IOHIDManager` used for hot-plug monitoring, and it pumps the *calling* thread's run loop
/// while waiting. Call it from a background queue, never from the main thread.
public final class HIDChannel {
    private let device: IOHIDDevice
    private let inputBuffer: UnsafeMutablePointer<UInt8>
    private let inputSize: Int
    private var pending: [[UInt8]] = []

    public init(registryEntryID: UInt64) throws {
        let matching = IORegistryEntryIDMatching(registryEntryID)
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { throw HIDError.notFound("HID interface \(registryEntryID) is gone") }
        defer { IOObjectRelease(service) }
        guard let dev = IOHIDDeviceCreate(kCFAllocatorDefault, service) else { throw HIDError.createFailed }
        device = dev
        let maxIn = (IOHIDDeviceGetProperty(dev, kIOHIDMaxInputReportSizeKey as CFString) as? Int) ?? 64
        inputSize = max(maxIn, 64)
        inputBuffer = .allocate(capacity: inputSize)
        inputBuffer.initialize(repeating: 0, count: inputSize)

        let r = IOHIDDeviceOpen(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        guard r == kIOReturnSuccess else {
            inputBuffer.deallocate()
            throw HIDError.openFailed(r)
        }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(dev, inputBuffer, inputSize, { ctx, _, _, _, _, report, length in
            guard let ctx else { return }
            let me = Unmanaged<HIDChannel>.fromOpaque(ctx).takeUnretainedValue()
            me.pending.append(Array(UnsafeBufferPointer(start: report, count: length)))
        }, ctx)
        IOHIDDeviceScheduleWithRunLoop(dev, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    deinit {
        IOHIDDeviceRegisterInputReportCallback(device, inputBuffer, inputSize, nil, nil)
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        inputBuffer.deallocate()
    }

    /// Send a report. Like hidapi: byte 0 is the report ID; when it is 0 it is not transmitted.
    public func send(_ bytes: [UInt8], type: IOHIDReportType) throws {
        let reportID = bytes.first ?? 0
        let r: IOReturn = bytes.withUnsafeBufferPointer { buf in
            if reportID == 0 {
                return IOHIDDeviceSetReport(device, type, 0, buf.baseAddress! + 1, buf.count - 1)
            }
            return IOHIDDeviceSetReport(device, type, CFIndex(reportID), buf.baseAddress!, buf.count)
        }
        guard r == kIOReturnSuccess else { throw HIDError.sendFailed(r) }
    }

    /// Drop any reports that arrived before a request.
    public func drain() {
        CFRunLoopRunInMode(.defaultMode, 0.01, false)
        pending.removeAll()
    }

    /// Wait for the next input report that satisfies `accept`.
    public func receive(timeout: TimeInterval = 1.0, where accept: ([UInt8]) -> Bool = { _ in true }) throws -> [UInt8] {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            while !pending.isEmpty {
                let report = pending.removeFirst()
                if accept(report) { return report }
            }
            // Sleep until a report arrives or the deadline passes, instead of polling.
            let remaining = deadline.timeIntervalSinceNow
            if remaining > 0 { CFRunLoopRunInMode(.defaultMode, remaining, true) }
        }
        throw HIDError.timeout
    }
}
