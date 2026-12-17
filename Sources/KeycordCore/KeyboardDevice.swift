import Foundation

/// One HID interface (an `IOHIDDevice` in IOKit terms) of a physical keyboard.
public struct HIDInterface: Hashable, Sendable {
    public let registryID: UInt64
    public let usages: [UsagePair]
    public let maxInputReportSize: Int
    public let maxFeatureReportSize: Int
}

/// A physical keyboard: all HID interfaces that share vendor, product and location.
public struct KeyboardDevice: Identifiable, Hashable, Sendable {
    /// Stable across replugs: used to key stats, profile rules and remaps.
    public let id: String
    public let name: String
    public let brand: String
    public let vendorID: Int
    public let productID: Int
    public let serial: String?
    public let firmware: Int?
    public let transport: Transport
    public let kind: DeviceKind
    public let battery: Int?
    public let capabilities: Set<Capability>
    public let interfaces: [HIDInterface]
    public let locationID: Int?

    public var vidpid: String { String(format: "%04X:%04X", vendorID, productID) }

    /// The interface used for Wooting config commands, and whether it is the multi-report kind.
    public var wootingConfigInterface: (id: UInt64, multiReport: Bool)? {
        if let i = interfaces.first(where: { $0.usages.contains(.wootingConfigV3) }) { return (i.registryID, true) }
        if let i = interfaces.first(where: { $0.usages.contains(.wootingConfigV2) }) { return (i.registryID, false) }
        return nil
    }

    public var viaInterface: UInt64? {
        interfaces.first(where: { $0.usages.contains(.qmkRawHID) })?.registryID
    }

    /// Has a mouse, pointer or touch pad interface: a mouse, a trackpad, a laptop's built-in
    /// keyboard and trackpad, a receiver, and some keyboards with a mouse-keys interface.
    public var hasPointer: Bool { interfaces.contains { DeviceCatalog.isPointer(usages: Set($0.usages)) } }

    public var keyboardInterfaceIDs: Set<UInt64> {
        Set(interfaces.filter { $0.usages.contains(.keyboard) || $0.usages.contains(.keypad) }.map(\.registryID))
    }

    public var firmwareString: String? {
        guard let f = firmware else { return nil }
        // USB bcdDevice: 0x0250 -> "2.50"
        return String(format: "%X.%02X", f >> 8, f & 0xFF)
    }

    /// A laptop's keyboard and trackpad are one HID device; Keycord lists them apart. The keyboard
    /// keeps the device's id (and its key counts), the trackpad gets the id with this suffix.
    public static let trackpadSuffix = ":trackpad"

    /// For a built-in trackpad's id, the id the keyboard and trackpad shared when they were one device.
    public static func combinedID(ofTrackpad id: String) -> String? {
        id.hasSuffix(trackpadSuffix) ? String(id.dropLast(trackpadSuffix.count)) : nil
    }

    /// SF Symbol: a laptop for the built-in keyboard, otherwise the kind's own.
    public var symbol: String { transport == .builtIn && kind == .keyboard ? "laptopcomputer" : kind.symbol }

    public static func stableID(vendorID: Int, productID: Int, serial: String?, locationID: Int?) -> String {
        let base = String(format: "%04x:%04x", vendorID, productID)
        if let s = serial, !s.isEmpty { return "\(base):\(s)" }
        if let l = locationID { return "\(base):loc\(String(l, radix: 16))" }
        return base
    }
}

/// Raw properties of one interface, as read from IOKit. Kept separate so grouping is testable.
public struct RawInterface: Sendable {
    public var registryID: UInt64
    public var vendorID: Int
    public var productID: Int
    public var product: String
    public var manufacturer: String?
    public var serial: String?
    public var transport: String?
    public var locationID: Int?
    public var version: Int?
    public var usages: [UsagePair]
    public var maxInput: Int
    public var maxFeature: Int
    public var battery: Int?

    public init(registryID: UInt64, vendorID: Int, productID: Int, product: String, manufacturer: String? = nil,
                serial: String? = nil, transport: String? = nil, locationID: Int? = nil, version: Int? = nil,
                usages: [UsagePair], maxInput: Int = 0, maxFeature: Int = 0, battery: Int? = nil) {
        self.registryID = registryID; self.vendorID = vendorID; self.productID = productID
        self.product = product; self.manufacturer = manufacturer; self.serial = serial
        self.transport = transport; self.locationID = locationID; self.version = version
        self.usages = usages; self.maxInput = maxInput; self.maxFeature = maxFeature; self.battery = battery
    }
}

public enum DeviceGrouper {
    /// Group interfaces into physical keyboards. Devices without a keyboard/keypad interface are dropped.
    public static func group(_ raws: [RawInterface]) -> [KeyboardDevice] {
        var buckets: [String: [RawInterface]] = [:]
        var order: [String] = []
        // IOKit can hand back one interface twice when it matches several usages; keep one.
        var seen = Set<UInt64>()
        for r in raws where (r.vendorID != 0 || r.productID != 0) && seen.insert(r.registryID).inserted {
            // Interfaces of one USB device share LocationID; Bluetooth devices share serial/address.
            let key = String(format: "%04x:%04x:", r.vendorID, r.productID) + (r.locationID.map { String($0) } ?? r.serial ?? r.product)
            if buckets[key] == nil { order.append(key) }
            buckets[key, default: []].append(r)
        }
        var devices: [KeyboardDevice] = []
        for key in order {
            let parts = buckets[key]!
            let usages = Set(parts.flatMap(\.usages))
            guard DeviceCatalog.isKeyboard(usages: usages) || DeviceCatalog.isPointer(usages: usages) else { continue }
            let first = parts.first!
            let serial = parts.compactMap(\.serial).first(where: { !$0.isEmpty })
            let battery = parts.compactMap(\.battery).first
            let product = parts.map(\.product).first(where: { !$0.isEmpty }) ?? ""
            let manufacturer = parts.compactMap(\.manufacturer).first
            let transport = Transport.from(ioTransport: parts.compactMap(\.transport).first,
                                           product: product, vendorID: first.vendorID, productID: first.productID)
            let id = KeyboardDevice.stableID(vendorID: first.vendorID, productID: first.productID, serial: serial,
                                             locationID: first.locationID)
            func device(_ parts: [RawInterface], id: String, name: String, kind: DeviceKind) -> KeyboardDevice {
                let usages = Set(parts.flatMap(\.usages))
                return KeyboardDevice(
                    id: id, name: name,
                    brand: DeviceCatalog.brand(vendorID: first.vendorID, manufacturer: manufacturer, product: product),
                    vendorID: first.vendorID,
                    productID: first.productID,
                    serial: serial,
                    firmware: parts.compactMap(\.version).first,
                    transport: transport,
                    kind: kind,
                    battery: battery,
                    capabilities: DeviceCatalog.capabilities(vendorID: first.vendorID, usages: usages, hasBattery: battery != nil),
                    interfaces: parts.map { HIDInterface(registryID: $0.registryID, usages: $0.usages,
                                                         maxInputReportSize: $0.maxInput, maxFeatureReportSize: $0.maxFeature) },
                    locationID: first.locationID
                )
            }
            let name = DeviceCatalog.displayName(vendorID: first.vendorID, productID: first.productID, product: product,
                                                 manufacturer: manufacturer)
            // A laptop's keyboard and trackpad: one HID device, two things in the hand, as in
            // System Settings. External keyboards keep a mouse-keys or receiver interface.
            let pointerParts = parts.filter { DeviceCatalog.isPointer(usages: Set($0.usages)) }
            if transport == .builtIn, DeviceCatalog.isKeyboard(usages: usages), !pointerParts.isEmpty {
                let keyboardParts = parts.filter { !DeviceCatalog.isPointer(usages: Set($0.usages)) }
                devices.append(device(keyboardParts, id: id, name: name, kind: .keyboard))
                devices.append(device(pointerParts, id: id + KeyboardDevice.trackpadSuffix,
                                      name: String(localized: "Built-in Trackpad"), kind: .trackpad))
                continue
            }
            devices.append(device(parts, id: id, name: name,
                                  kind: DeviceCatalog.kind(vendorID: first.vendorID, product: product, usages: usages)))
        }
        // Stable order: external keyboards, the built-in one, mice and trackpads, security keys; by name within each.
        func rank(_ d: KeyboardDevice) -> Int {
            switch d.kind {
            case .keyboard: return d.transport == .builtIn ? 1 : 0
            case .mouse, .trackpad: return 2
            case .securityKey: return 3
            }
        }
        return devices.sorted {
            if rank($0) != rank($1) { return rank($0) < rank($1) }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
