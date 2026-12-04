import Foundation
import IOKit
import IOKit.hid

public enum InputMonitoringAccess: Sendable {
    case granted, denied, unknown

    public static var current: InputMonitoringAccess {
        switch IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) {
        case kIOHIDAccessTypeGranted: return .granted
        case kIOHIDAccessTypeDenied: return .denied
        default: return .unknown
        }
    }

    /// Shows the system prompt the first time; afterwards the user must use System Settings.
    @discardableResult
    public static func request() -> Bool { IOHIDRequestAccess(kIOHIDRequestTypeListenEvent) }
}

/// Counts key-down events per HID interface. Requires Input Monitoring.
/// Listens only: it never seizes devices or alters input.
public final class KeyCapture {
    /// (interface registry ID, HID usage, key down?) — key-ups are needed to track held modifiers.
    public var onKey: ((UInt64, UInt16, Bool) -> Void)?
    private let manager: IOHIDManager
    private var interfaceIDs: [IOHIDDevice: UInt64] = [:]
    public private(set) var isRunning = false

    /// `allValues`: report every input value, including vendor pages (for diagnosing devices).
    public init(allValues: Bool = false) {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching = [UsagePair.keyboard, .keypad].map {
            [kIOHIDDeviceUsagePageKey: $0.page, kIOHIDDeviceUsageKey: $0.usage] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        IOHIDManagerSetInputValueMatching(manager, [kIOHIDElementUsagePageKey: 0x07] as CFDictionary)
    }

    @discardableResult
    public func start() -> IOReturn {
        guard !isRunning else { return kIOReturnSuccess }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(manager, { ctx, _, _, value in
            let me = Unmanaged<KeyCapture>.fromOpaque(ctx!).takeUnretainedValue()
            me.handle(value)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        isRunning = r == kIOReturnSuccess
        if !isRunning { IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue) }
        return r
    }

    public func stop() {
        guard isRunning else { return }
        IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        interfaceIDs.removeAll()
        isRunning = false
    }

    private func handle(_ value: IOHIDValue) {
        let element = IOHIDValueGetElement(value)
        guard IOHIDElementGetUsagePage(element) == 0x07 else { return }
        let usage = IOHIDElementGetUsage(element)
        guard KeyNames.isCountable(usage) else { return }
        let v = IOHIDValueGetIntegerValue(value)
        guard v == 0 || v == 1 else { return }
        let device = IOHIDElementGetDevice(element)
        let id: UInt64
        if let cached = interfaceIDs[device] {
            id = cached
        } else {
            var entry: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &entry)
            interfaceIDs[device] = entry
            id = entry
        }
        onKey?(id, UInt16(usage), v == 1)
    }
}

/// Listens to mice and trackpads at the HID level only to learn *which* device is active; the
/// clicks, scrolling and travel themselves are counted from screen events. Requires Input
/// Monitoring, like key counting. Listens only: it never seizes devices or alters input.
public final class PointerCapture {
    /// Interface registry ID of a pointer interface that just reported a value, and the value's usage page.
    public var onActivity: ((UInt64, UInt32) -> Void)?
    private let manager: IOHIDManager
    private var interfaceIDs: [IOHIDDevice: UInt64] = [:]
    private var lastReport: [UInt64: TimeInterval] = [:]
    public private(set) var isRunning = false

    /// `allValues`: report every input value, including vendor pages (for diagnosing devices).
    public init(allValues: Bool = false) {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching = [UsagePair.mouse, .pointer, .touchpad].map {
            [kIOHIDDeviceUsagePageKey: $0.page, kIOHIDDeviceUsageKey: $0.usage] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
        // Buttons, X / Y, wheel and horizontal pan (AC Pan) only.
        let values: [[String: Any]] = [
            [kIOHIDElementUsagePageKey: 0x09],
            [kIOHIDElementUsagePageKey: 0x01, kIOHIDElementUsageKey: 0x30],
            [kIOHIDElementUsagePageKey: 0x01, kIOHIDElementUsageKey: 0x31],
            [kIOHIDElementUsagePageKey: 0x01, kIOHIDElementUsageKey: 0x38],
            [kIOHIDElementUsagePageKey: 0x0C, kIOHIDElementUsageKey: 0x238],
        ]
        if !allValues { IOHIDManagerSetInputValueMatchingMultiple(manager, values as CFArray) }
    }

    @discardableResult
    public func start() -> IOReturn {
        guard !isRunning else { return kIOReturnSuccess }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterInputValueCallback(manager, { ctx, _, _, value in
            Unmanaged<PointerCapture>.fromOpaque(ctx!).takeUnretainedValue().handle(value)
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let r = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        isRunning = r == kIOReturnSuccess
        if !isRunning { IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue) }
        return r
    }

    public func stop() {
        guard isRunning else { return }
        IOHIDManagerRegisterInputValueCallback(manager, nil, nil)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        interfaceIDs.removeAll()
        lastReport.removeAll()
        isRunning = false
    }

    private func handle(_ value: IOHIDValue) {
        // Relative X / Y of 0 and released buttons still mean the device is in use.
        let element = IOHIDValueGetElement(value)
        let device = IOHIDElementGetDevice(element)
        let id: UInt64
        if let cached = interfaceIDs[device] {
            id = cached
        } else {
            var entry: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(device), &entry)
            interfaceIDs[device] = entry
            id = entry
        }
        // A gaming mouse reports up to 1000 times a second; tell the app at most every 20 ms.
        let now = ProcessInfo.processInfo.systemUptime
        if let l = lastReport[id], now - l < 0.02 { return }
        lastReport[id] = now
        onActivity?(id, IOHIDElementGetUsagePage(element))
    }
}
