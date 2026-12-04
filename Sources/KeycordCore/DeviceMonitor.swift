import Foundation
import IOKit
import IOKit.hid

/// Watches HID hot-plug and keeps a grouped list of connected keyboards, mice and trackpads.
/// Does not open any device, so it works without Input Monitoring permission.
public final class DeviceMonitor {
    public private(set) var devices: [KeyboardDevice] = []
    public var onChange: (([KeyboardDevice]) -> Void)?

    private let manager: IOHIDManager
    private var pendingRebuild: DispatchWorkItem?
    private var batteryTimer: Timer?

    /// Usages that make an interface interesting: keyboards, mice and trackpads, plus the vendor
    /// config pages we speak.
    static let matchUsages: [UsagePair] = [.keyboard, .keypad, .mouse, .pointer, .touchpad,
                                           .qmkRawHID, .wootingConfigV3, .wootingConfigV2]

    public init() {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching = Self.matchUsages.map {
            [kIOHIDDeviceUsagePageKey: $0.page, kIOHIDDeviceUsageKey: $0.usage] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matching as CFArray)
    }

    /// Start monitoring on the current (main) run loop.
    public func start() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(manager, { ctx, _, _, _ in
            Unmanaged<DeviceMonitor>.fromOpaque(ctx!).takeUnretainedValue().scheduleRebuild()
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(manager, { ctx, _, _, _ in
            Unmanaged<DeviceMonitor>.fromOpaque(ctx!).takeUnretainedValue().scheduleRebuild()
        }, ctx)
        IOHIDManagerScheduleWithRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        rebuild()
        // Battery levels change slowly and IOKit does not notify; poll gently.
        batteryTimer = Timer.scheduledTimer(withTimeInterval: 120, repeats: true) { [weak self] _ in self?.rebuild() }
        batteryTimer?.tolerance = 30
    }

    public func stop() {
        batteryTimer?.invalidate()
        IOHIDManagerUnscheduleFromRunLoop(manager, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
    }

    /// Interfaces of one keyboard arrive one by one; coalesce into a single update.
    private func scheduleRebuild() {
        pendingRebuild?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.rebuild() }
        pendingRebuild = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    public func rebuild() {
        let set = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice> ?? []
        let raws = set.map(Self.readRaw)
        let grouped = DeviceGrouper.group(raws)
        if grouped != devices {
            devices = grouped
            onChange?(grouped)
        }
    }

    /// One-shot enumeration for the CLI.
    public static func snapshot() -> [KeyboardDevice] {
        let m = DeviceMonitor()
        let set = IOHIDManagerCopyDevices(m.manager) as? Set<IOHIDDevice> ?? []
        return DeviceGrouper.group(set.map(readRaw))
    }

    static func readRaw(_ d: IOHIDDevice) -> RawInterface {
        func prop<T>(_ key: String) -> T? { IOHIDDeviceGetProperty(d, key as CFString) as? T }
        let service = IOHIDDeviceGetService(d)
        var entryID: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(service, &entryID)
        let pairs: [UsagePair] = (prop(kIOHIDDeviceUsagePairsKey) as [[String: Any]]?)?.compactMap {
            guard let p = $0[kIOHIDDeviceUsagePageKey] as? Int, let u = $0[kIOHIDDeviceUsageKey] as? Int else { return nil }
            return UsagePair(UInt32(p), UInt32(u))
        } ?? []
        return RawInterface(
            registryID: entryID,
            vendorID: prop(kIOHIDVendorIDKey) ?? 0,
            productID: prop(kIOHIDProductIDKey) ?? 0,
            product: prop(kIOHIDProductKey) ?? "",
            manufacturer: prop(kIOHIDManufacturerKey),
            serial: prop(kIOHIDSerialNumberKey),
            transport: prop(kIOHIDTransportKey),
            locationID: prop(kIOHIDLocationIDKey),
            version: prop(kIOHIDVersionNumberKey),
            usages: pairs,
            maxInput: prop(kIOHIDMaxInputReportSizeKey) ?? 0,
            maxFeature: prop(kIOHIDMaxFeatureReportSizeKey) ?? 0,
            battery: batteryPercent(service: service)
        )
    }

    /// macOS publishes `BatteryPercent` for Bluetooth keyboards on a nearby registry entry
    /// (the HID event service child, or the transport parent). Search both ways.
    static func batteryPercent(service: io_service_t) -> Int? {
        for options in [IOOptionBits(kIORegistryIterateRecursively),
                        IOOptionBits(kIORegistryIterateRecursively | kIORegistryIterateParents)] {
            if let v = IORegistryEntrySearchCFProperty(service, kIOServicePlane, "BatteryPercent" as CFString,
                                                       kCFAllocatorDefault, options) as? Int, (0...100).contains(v) {
                return v
            }
        }
        return nil
    }
}

extension DeviceMonitor {
    /// Registry IDs of every HID interface of a model on a usage page — including pages the
    /// keyboard monitor does not match (for example the Wooting analog page 0xFF53).
    public static func allInterfaces(vendorID: Int, productID: Int, usagePage: UInt32) -> [UInt64] {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        IOHIDManagerSetDeviceMatching(m, [kIOHIDVendorIDKey: vendorID, kIOHIDProductIDKey: productID,
                                          kIOHIDDeviceUsagePageKey: usagePage] as CFDictionary)
        let set = IOHIDManagerCopyDevices(m) as? Set<IOHIDDevice> ?? []
        return set.map { d in
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(IOHIDDeviceGetService(d), &id)
            return id
        }
    }
}

/// The I/O registry below a HID device.
public enum HIDRegistry {
    /// Registry IDs of every service below one HID device, the device included.
    ///
    /// A pointer event carries the registry ID of the event service that produced it (CGEvent
    /// field 87). That service sits below the device's `IOHIDDevice`: for a Bluetooth mouse it is
    /// `AppleUserHIDEventService` two levels down, for a MacBook trackpad `AppleMultitouchDevice`
    /// three levels down. Mapping every descendant back to its device names the sender exactly.
    public static func descendants(of registryID: UInt64) -> [UInt64] {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(registryID))
        guard service != 0 else { return [] }
        defer { IOObjectRelease(service) }
        var iterator: io_iterator_t = 0
        guard IORegistryEntryCreateIterator(service, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively),
                                            &iterator) == KERN_SUCCESS else { return [registryID] }
        defer { IOObjectRelease(iterator) }
        var ids = [registryID]
        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            var id: UInt64 = 0
            if IORegistryEntryGetRegistryEntryID(entry, &id) == KERN_SUCCESS { ids.append(id) }
            IOObjectRelease(entry)
        }
        return ids
    }
}
