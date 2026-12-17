import Foundation

/// A HID usage page + usage pair, as reported in an interface's `DeviceUsagePairs`.
public struct UsagePair: Hashable, Codable, Sendable, CustomStringConvertible {
    public let page: UInt32
    public let usage: UInt32
    public init(_ page: UInt32, _ usage: UInt32) { self.page = page; self.usage = usage }
    public var description: String { String(format: "0x%04X/0x%02X", page, usage) }

    public static let keyboard = UsagePair(0x01, 0x06)
    public static let keypad = UsagePair(0x01, 0x07)
    public static let mouse = UsagePair(0x01, 0x02)
    public static let pointer = UsagePair(0x01, 0x01)
    /// Digitizer touch pad (HID Usage Tables, Digitizers page 0x0D, usage 0x05).
    public static let touchpad = UsagePair(0x0D, 0x05)
    public static let gamepad = UsagePair(0x01, 0x05)
    public static let systemControl = UsagePair(0x01, 0x80)
    public static let consumer = UsagePair(0x0C, 0x01)
    /// FIDO / U2F authenticator (FIDO Alliance usage page 0xF1D0).
    public static let fido = UsagePair(0xF1D0, 0x01)
    /// QMK / VIA raw HID (quantum/usb_descriptor_common.h: RAW_USAGE_PAGE 0xFF60, RAW_USAGE_ID 0x61).
    public static let qmkRawHID = UsagePair(0xFF60, 0x61)
    /// Wooting config interface, legacy (wooting-rgb-sdk CFG_USAGE_PAGE 0x1337).
    public static let wootingConfigV2 = UsagePair(0x1337, 0x01)
    /// Wooting config interface, multi-report (wooting-rgb-sdk CFG_V3_USAGE_PAGE 0xFF55).
    public static let wootingConfigV3 = UsagePair(0xFF55, 0x01)
}

public enum Capability: String, Codable, Sendable, CaseIterable {
    /// Hardware profiles that can be read and switched (Wooting).
    case wootingProfiles
    /// VIA / QMK raw HID: protocol version, uptime, layer count.
    case via
    /// Battery level reported by macOS.
    case battery
}

/// What a device really is. Mice with programmable buttons and security keys that type
/// one-time passwords both show up to macOS as keyboards; mice and trackpads also report
/// pointer interfaces, which Keycord counts as clicks, scrolling and cursor travel.
public enum DeviceKind: String, Codable, Sendable, CaseIterable {
    case keyboard
    case mouse
    case trackpad
    case securityKey

    public var title: String {
        switch self {
        case .keyboard: return String(localized: "Keyboard")
        case .mouse: return String(localized: "Mouse")
        case .trackpad: return String(localized: "Trackpad")
        case .securityKey: return String(localized: "Security key")
        }
    }

    public var symbol: String {
        switch self {
        case .keyboard: return "keyboard"
        case .mouse: return "computermouse"
        case .trackpad: return "rectangle.and.hand.point.up.left"
        case .securityKey: return "key.horizontal"
        }
    }

    public var isPointer: Bool { self == .mouse || self == .trackpad }

    /// Counted unless the user says otherwise. A security key types one-time passwords, which
    /// is not typing; keyboards, mice and trackpads are all counted.
    public var countsByDefault: Bool { self != .securityKey }
}

public enum Transport: String, Codable, Sendable {
    case usb = "USB"
    case bluetooth = "Bluetooth"
    case bluetoothLE = "Bluetooth LE"
    case receiver = "2.4G"
    case builtIn = "Built-in"
    case unknown = "Unknown"

    /// Map IOKit's `Transport` property plus product name hints.
    public static func from(ioTransport: String?, product: String, vendorID: Int, productID: Int) -> Transport {
        let t = (ioTransport ?? "").lowercased()
        if t == "spi" || t == "fifo" || t == "i2c" || product.lowercased().contains("internal") { return .builtIn }
        if t.contains("bluetooth low energy") || t == "ble" { return .bluetoothLE }
        if t.contains("bluetooth") { return .bluetooth }
        if t == "usb" {
            if DeviceCatalog.isWirelessReceiver(vendorID: vendorID, productID: productID, product: product) { return .receiver }
            return .usb
        }
        return .unknown
    }

    /// Shown to the user; the raw value is what is stored.
    public var title: String {
        switch self {
        case .usb: return "USB"
        case .bluetooth: return String(localized: "Bluetooth", comment: "Connection type; Apple's name for it in your language")
        case .bluetoothLE: return String(localized: "Bluetooth LE", comment: "Connection type, Bluetooth Low Energy; keep short")
        case .receiver: return String(localized: "2.4 GHz receiver")
        case .builtIn: return String(localized: "Built-in")
        case .unknown: return String(localized: "Unknown connection")
        }
    }

    public var symbol: String {
        switch self {
        case .usb: return "cable.connector"
        case .bluetooth, .bluetoothLE: return "dot.radiowaves.left.and.right"
        case .receiver: return "antenna.radiowaves.left.and.right"
        case .builtIn: return "laptopcomputer"
        case .unknown: return "questionmark.circle"
        }
    }
}

public struct Brand: Sendable, Equatable {
    public let name: String
    /// Where the vendor ID was verified.
    public let source: String
}

public enum DeviceCatalog {
    /// Vendor IDs checked against primary sources:
    /// - "usb.ids": linux-usb.org USB ID repository
    /// - "qmk": keyboards.qmk.fm/v1/usb.json (vendor IDs used by QMK keyboard definitions)
    /// - "wooting-sdk": WootingKb/wooting-rgb-sdk src/wooting-usb.c
    public static let vendors: [Int: Brand] = [
        0x31E3: Brand(name: "Wooting", source: "wooting-sdk"),
        0x03EB: Brand(name: "Wooting", source: "wooting-sdk (legacy, Atmel VID)"),
        0x3434: Brand(name: "Keychron", source: "qmk"),
        0x046D: Brand(name: "Logitech", source: "usb.ids"),
        0x1532: Brand(name: "Razer", source: "usb.ids"),
        0x1B1C: Brand(name: "Corsair", source: "usb.ids"),
        0x1038: Brand(name: "SteelSeries", source: "usb.ids"),
        0x04FE: Brand(name: "HHKB (PFU)", source: "usb.ids"),
        0x0853: Brand(name: "Topre", source: "usb.ids"),
        0x05AC: Brand(name: "Apple", source: "usb.ids"),
        0x004C: Brand(name: "Apple", source: "Bluetooth SIG company identifier (Bluetooth keyboards)"),
        0x0951: Brand(name: "HyperX", source: "usb.ids (Kingston)"),
        0x24AE: Brand(name: "Rapoo", source: "usb.ids"),
        0x1050: Brand(name: "Yubico", source: "usb.ids"),
        0x045E: Brand(name: "Microsoft", source: "usb.ids"),
        0x046A: Brand(name: "Cherry", source: "usb.ids"),
        0x1E7D: Brand(name: "ROCCAT", source: "usb.ids"),
        0x2516: Brand(name: "Cooler Master", source: "usb.ids"),
        0x0B05: Brand(name: "ASUS ROG", source: "usb.ids"),
        0x2DC8: Brand(name: "8BitDo", source: "usb.ids"),
        0x3297: Brand(name: "ZSA", source: "qmk"),
        0x359B: Brand(name: "Drop", source: "qmk"),
        0x320F: Brand(name: "Glorious", source: "qmk"),
        0x342D: Brand(name: "Epomaker", source: "qmk"),
        0xFFFE: Brand(name: "Akko / MonsGeek", source: "qmk"),
        0x445B: Brand(name: "Ducky", source: "qmk"),
        0xCB10: Brand(name: "Keebio", source: "qmk"),
        0xCA04: Brand(name: "CannonKeys", source: "qmk"),
        0x8968: Brand(name: "NovelKeys", source: "qmk"),
        0x4B42: Brand(name: "KBDfans", source: "qmk"),
        0x8D1D: Brand(name: "splitkb", source: "qmk"),
        0xA8F8: Brand(name: "Bastard Keyboards", source: "qmk"),
        0xEDED: Brand(name: "MelGeek", source: "qmk"),
        0x00DE: Brand(name: "Mode Designs", source: "qmk"),
        0x4F53: Brand(name: "Qwertykeys / Owlab", source: "qmk"),
        0x6964: Brand(name: "IDOBAO", source: "qmk"),
        0x1480: Brand(name: "Royal Kludge", source: "qmk"),
        0x369B: Brand(name: "Redragon", source: "qmk"),
        0xD60D: Brand(name: "Durgod", source: "qmk"),
        0x1EA7: Brand(name: "Skyloong", source: "qmk"),
        0xFEED: Brand(name: "QMK (handwired)", source: "qmk"),
    ]

    /// Wooting product IDs from wooting-rgb-sdk. The low nibble (0-2) is an
    /// alternative PID for gamepad driver modes, so match on `pid & 0xFFF0`.
    public static let wootingModels: [Int: String] = [
        0xFF01: "Wooting One",
        0x1100: "Wooting One",
        0xFF02: "Wooting Two",
        0x1200: "Wooting Two",
        0x1210: "Wooting Two Lekker",
        0x1220: "Wooting Two HE",
        0x1230: "Wooting Two HE (ARM)",
        0x1300: "Wooting 60HE",
        0x1310: "Wooting 60HE (ARM)",
        0x1320: "Wooting 60HE+",
        0x1340: "Wooting 60HE v2",
        0x1400: "Wooting 80HE",
        0x1500: "Wooting UwU",
        0x1510: "Wooting UwU RGB",
    ]

    public static func isWooting(vendorID: Int) -> Bool { vendorID == 0x31E3 || vendorID == 0x03EB }

    public static func wootingModel(productID: Int) -> String? {
        if let exact = wootingModels[productID] { return exact }
        return wootingModels[productID & 0xFFF0]
    }

    /// Logitech Unifying (C52B, C532) / Bolt (C548) / Lightspeed (C539, C53A, C541, C547) receivers.
    static let logitechReceivers: Set<Int> = [0xC52B, 0xC532, 0xC548, 0xC539, 0xC53A, 0xC541, 0xC547, 0xC534]

    public static func isWirelessReceiver(vendorID: Int, productID: Int, product: String) -> Bool {
        if vendorID == 0x046D && logitechReceivers.contains(productID) { return true }
        let p = product.lowercased()
        return p.contains("receiver") || p.contains("dongle") || p.contains("2.4g") || p.contains("wireless")
    }

    /// Chip makers whose vendor IDs many small keyboard brands ship with (usb.ids).
    public static let chipVendors: [Int: String] = [
        0x0C45: "Microdia", 0x04D9: "Holtek", 0x1A2C: "China Resource Semico", 0x0416: "Winbond",
    ]
    /// Vendor IDs shared by several brands, where the device's own strings say more.
    static let sharedVendors: Set<Int> = [0xFFFE, 0xFEED, 0x05AC, 0x004C]

    /// Brand names as they start product strings, lowercased -> display name.
    static let productBrands: [String: String] = {
        var m: [String: String] = [:]
        for b in vendors.values where !b.name.contains(" ") && !b.name.contains("(") { m[b.name.lowercased()] = b.name }
        let extra = ["akko": "Akko", "monsgeek": "MonsGeek", "hhkb": "HHKB (PFU)", "happy hacking": "HHKB (PFU)",
                     "nuphy": "NuPhy", "varmilo": "Varmilo", "leopold": "Leopold", "filco": "Filco",
                     "realforce": "Topre", "lofree": "Lofree", "ajazz": "Ajazz", "aula": "Aula", "rk": "Royal Kludge",
                     "royal kludge": "Royal Kludge", "logi": "Logitech", "zsa": "ZSA", "moonlander": "ZSA", "ergodox": "ZSA"]
        m.merge(extra) { a, _ in a }
        return m
    }()

    static func brandNamed(in product: String) -> String? {
        let p = product.lowercased()
        // Longest match first, ending at a non-letter: "RK61" is Royal Kludge, "Rkfoo" is not.
        for key in productBrands.keys.sorted(by: { $0.count > $1.count }) where p.hasPrefix(key) {
            let rest = p.dropFirst(key.count)
            if rest.isEmpty || !(rest.first!.isLetter) { return productBrands[key] }
        }
        return nil
    }

    /// Brand: the vendor ID when it belongs to one brand; otherwise the product name or the
    /// manufacturer string. Keychron K-series boards over Bluetooth, for example, report Apple's
    /// 05AC:024F, and Akko and MonsGeek share 0xFFFE.
    public static func brand(vendorID: Int, manufacturer: String?, product: String = "") -> String {
        let maker = manufacturer?.trimmingCharacters(in: .whitespaces).nilIfEmpty
        if sharedVendors.contains(vendorID) || chipVendors[vendorID] != nil {
            if let b = brandNamed(in: product) { return b }
            if vendorID != 0x05AC && vendorID != 0x004C, let m = maker { return m }
        }
        if let b = vendors[vendorID] { return b.name }
        if let b = brandNamed(in: product) { return b }
        if let m = maker { return m }
        if let chip = chipVendors[vendorID] { return "Unbranded (\(chip) chip)" }
        return String(format: "Vendor 0x%04X", vendorID)
    }

    /// Model names for devices whose own product string says little ("USB Receiver").
    /// Keyed by `vendorID << 16 | productID`; names from usb.ids and QMK keyboard.json files.
    public static let knownModels: [Int: String] = [
        0x046D_C548: "Logi Bolt Receiver", 0x046D_C52B: "Logitech Unifying Receiver",
        0x046D_C532: "Logitech Unifying Receiver", 0x046D_C534: "Logitech Nano Receiver",
        0x046D_C539: "Logitech Lightspeed Receiver",
        0x046D_C33E: "Logitech G915", 0x046D_C33F: "Logitech G815", 0x046D_C336: "Logitech G213",
        0x05AC_0267: "Magic Keyboard",
        0x04FE_0020: "HHKB Classic", 0x04FE_0021: "HHKB Professional HYBRID Type-S",
        0x1532_0226: "Razer Huntsman Elite", 0x1532_0227: "Razer Huntsman", 0x1532_0243: "Razer Huntsman Tournament Edition",
        0x1B1C_1B11: "Corsair K95 RGB", 0x1B1C_1B13: "Corsair K70 RGB",
        0x3297_1969: "ZSA Moonlander",
    ]

    static let genericProducts: Set<String> = [
        "", "keyboard", "usb keyboard", "usb receiver", "wireless receiver", "usb device", "2.4g receiver",
        "usb-hid keyboard", "hid keyboard", "gaming keyboard", "usb gaming keyboard", "wireless keyboard",
    ]

    /// Display name: a known model name, then the device's own product string (with the maker
    /// in front when the product string is only a model number, like MonsGeek's "M1").
    public static func displayName(vendorID: Int, productID: Int, product: String, manufacturer: String? = nil) -> String {
        if isWooting(vendorID: vendorID), let model = wootingModel(productID: productID) {
            return model
        }
        let trimmed = product.trimmingCharacters(in: .whitespaces)
        // A MacBook's own keyboard and trackpad report IOKit's internal name. The trackpad is
        // listed as its own device (`DeviceGrouper`), so this names the keyboard.
        if vendorID == 0x05AC, trimmed.lowercased().hasPrefix("apple internal keyboard") {
            return String(localized: "Built-in Keyboard")
        }
        if genericProducts.contains(trimmed.lowercased()) {
            if let model = knownModels[vendorID << 16 | productID] { return model }
            if trimmed.isEmpty { return String(format: "Keyboard %04X:%04X", vendorID, productID) }
            return trimmed
        }
        if let m = manufacturer?.trimmingCharacters(in: .whitespaces), !m.isEmpty, trimmed.count <= 4,
           !trimmed.lowercased().contains(m.lowercased()) {
            return "\(m) \(trimmed)"
        }
        return trimmed
    }

    /// Words in product names of mice that also expose a keyboard interface.
    static let mouseWords = ["mouse", "deathadder", "basilisk", "viper", "naga", "mamba", "mx master", "mx anywhere",
                             "superlight", "rival", "aerox", "kone", "pulsefire", "trackball", "g502", "g305", "g703"]
    static let securityKeyWords = ["yubikey", "nitrokey", "security key", "onlykey", "solokey", "fido", "u2f"]

    public static func kind(vendorID: Int, product: String, usages: Set<UsagePair>) -> DeviceKind {
        let p = product.lowercased()
        if vendorID == 0x1050 || usages.contains(.fido) || securityKeyWords.contains(where: p.contains) { return .securityKey }
        // "Apple Internal Keyboard / Trackpad" is the laptop's keyboard; its trackpad comes with it.
        if !p.contains("keyboard"), p.contains("trackpad") || p.contains("touchpad") || usages.contains(.touchpad) { return .trackpad }
        if !p.contains("keyboard"), !p.contains("receiver"), mouseWords.contains(where: p.contains) { return .mouse }
        if !isKeyboard(usages: usages), usages.contains(.mouse) || usages.contains(.pointer) { return .mouse }
        return .keyboard
    }

    public static func capabilities(vendorID: Int, usages: Set<UsagePair>, hasBattery: Bool) -> Set<Capability> {
        var caps = Set<Capability>()
        if isWooting(vendorID: vendorID),
           usages.contains(.wootingConfigV3) || usages.contains(.wootingConfigV2) {
            caps.insert(.wootingProfiles)
        }
        if usages.contains(.qmkRawHID) { caps.insert(.via) }
        if hasBattery { caps.insert(.battery) }
        return caps
    }

    /// A device counts as a keyboard if any interface is a Generic Desktop keyboard or keypad.
    public static func isKeyboard(usages: Set<UsagePair>) -> Bool {
        usages.contains(.keyboard) || usages.contains(.keypad)
    }

    /// Pointer interfaces: a mouse, a pointer, or a digitizer touch pad.
    public static func isPointer(usages: Set<UsagePair>) -> Bool {
        usages.contains(.mouse) || usages.contains(.pointer) || usages.contains(.touchpad)
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
