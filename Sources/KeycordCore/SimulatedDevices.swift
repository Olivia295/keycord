import Foundation

/// Keyboards from many brands, mice and trackpads, and a security key, as IOKit would report
/// their HID interfaces.
/// Used by the tests and by `Keycord --simulate` / `keycord probe --simulate` to exercise the
/// whole UI without owning every keyboard.
///
/// Vendor and product IDs are real: usb.ids (linux-usb.org), QMK `keyboard.json` files and the
/// Wooting SDK. Interface layouts follow what each kind of device exposes: a boot keyboard plus an
/// NKRO keyboard on gaming boards, mouse and consumer interfaces on receivers and QMK boards,
/// vendor pages for configuration. Registry IDs start at 0x7EED_0000_0000 so they never match
/// a real device, and the app never opens them.
public enum SimulatedDevices {
    public static let interfaces: [RawInterface] = {
        var all: [RawInterface] = []
        var n: UInt64 = 0
        func add(_ vid: Int, _ pid: Int, _ product: String, manufacturer: String? = nil, serial: String? = nil,
                 transport: String, location: Int? = nil, version: Int? = nil, battery: Int? = nil,
                 _ ifaces: [[UsagePair]], maxFeature: Int = 0) {
            n += 1
            for (i, usages) in ifaces.enumerated() {
                all.append(RawInterface(registryID: 0x7EED_0000_0000 | n << 8 | UInt64(i), vendorID: vid, productID: pid,
                                        product: product, manufacturer: manufacturer, serial: serial, transport: transport,
                                        locationID: location, version: version, usages: usages,
                                        maxInput: usages.contains(.wootingConfigV3) ? 2047 : 32,
                                        maxFeature: usages.contains(.wootingConfigV3) || usages.contains(.wootingConfigV2) ? 8 : maxFeature,
                                        battery: battery))
            }
        }
        let fff = UsagePair(0xFF00, 0x01)

        // Wooting: the 80HE layout is the one read from a real board (including its composite
        // system / consumer / mouse interface); the 60HE+ is in gamepad mode (alternative PID,
        // extra gamepad interface); the One uses the legacy config page.
        add(0x31E3, 0x1402, "Wooting 80HE", manufacturer: "Wooting", serial: "SIM80HE000001", transport: "USB",
            location: 0x0011_0000, version: 0x250,
            [[fff], [.keyboard], [.wootingConfigV3], [.systemControl, .consumer, .mouse, .pointer]])
        add(0x31E3, 0x1321, "Wooting 60HE+", manufacturer: "Wooting", serial: "SIM60HEP00002", transport: "USB",
            location: 0x0012_0000, version: 0x226, [[.keyboard], [.wootingConfigV3], [.gamepad]])
        add(0x31E3, 0x1100, "Wooting One", manufacturer: "Wooting", transport: "USB",
            location: 0x0013_0000, version: 0x140, [[.keyboard], [.wootingConfigV2]])

        // QMK / VIA boards (IDs from qmk_firmware keyboard.json).
        add(0x3434, 0x0121, "Keychron Q3", manufacturer: "Keychron", transport: "USB", location: 0x0021_0000, version: 0x100,
            [[.keyboard], [.qmkRawHID], [.mouse, .systemControl, .consumer]])
        // Two identical boards without serial numbers: told apart by USB location.
        add(0x3434, 0x0310, "Keychron V1", manufacturer: "Keychron", transport: "USB", location: 0x0022_1000, version: 0x100,
            [[.keyboard], [.qmkRawHID]])
        add(0x3434, 0x0310, "Keychron V1", manufacturer: "Keychron", transport: "USB", location: 0x0022_2000, version: 0x100,
            [[.keyboard], [.qmkRawHID]])
        add(0x3297, 0x1969, "Moonlander Mark I", manufacturer: "ZSA Technology Labs", transport: "USB", location: 0x0023_0000,
            [[.keyboard], [.qmkRawHID], [.mouse], [.consumer, .systemControl]])
        add(0xFFFE, 0x0005, "M1", manufacturer: "MonsGeek", transport: "USB", location: 0x0024_0000,
            [[.keyboard], [.qmkRawHID], [.consumer]])

        // Bluetooth: a Keychron K-series board reports Apple's 05AC:024F; Apple's own keyboard
        // uses the Bluetooth SIG company ID 0x004C; MX Keys is Bluetooth LE.
        add(0x05AC, 0x024F, "Keychron K2", serial: "dc-2c-26-00-00-01", transport: "Bluetooth", battery: 41,
            [[.keyboard, .consumer]])
        add(0x004C, 0x029C, "Magic Keyboard with Touch ID", manufacturer: "Apple Inc.", serial: "f0-b3-ec-00-00-02",
            transport: "Bluetooth", battery: 12, [[.keyboard, .consumer]])
        add(0x046D, 0xB35B, "MX Keys", manufacturer: "Logitech", serial: "d4-12-43-00-00-03", transport: "Bluetooth Low Energy",
            battery: 64, [[.keyboard], [.consumer], [UsagePair(0xFF43, 0x0202)]])

        // Receivers and wired boards with generic product strings, named from usb.ids.
        add(0x046D, 0xC548, "USB Receiver", manufacturer: "Logitech", transport: "USB", location: 0x0031_0000, version: 0x0405,
            [[.keyboard], [.mouse], [.consumer, .systemControl], [fff]])
        add(0x05AC, 0x0267, "Magic Keyboard", manufacturer: "Apple Inc.", serial: "F0T0000000000", transport: "USB",
            location: 0x0032_0000, version: 0x0101, [[.keyboard, .consumer]])
        add(0x04FE, 0x0021, "USB Keyboard", manufacturer: "PFU Limited", transport: "USB", location: 0x0033_0000,
            [[.keyboard]])
        add(0x1532, 0x0226, "Razer Huntsman Elite", manufacturer: "Razer", transport: "USB", location: 0x0034_0000, version: 0x0200,
            // Boot keyboard, NKRO keyboard with media keys, and a mouse interface for macros.
            [[.keyboard], [.keyboard, .consumer, .systemControl], [.mouse]])
        add(0x1B1C, 0x1B13, "Corsair K70 RGB Gaming Keyboard", manufacturer: "Corsair", transport: "USB", location: 0x0035_0000,
            [[.keyboard], [UsagePair(0xFFC2, 0x04)]], maxFeature: 64)
        // A no-name board built on a Holtek chip.
        add(0x04D9, 0xA0F8, "USB-HID Keyboard", transport: "USB", location: 0x0036_0000, [[.keyboard], [.consumer]])

        // Look-alikes: they report a keyboard interface but are not keyboards.
        add(0x1050, 0x0407, "YubiKey OTP+FIDO+CCID", manufacturer: "Yubico", transport: "USB", location: 0x0041_0000,
            version: 0x0543, [[.keyboard], [.fido]])
        // Mice and trackpads. The G502 also has a keyboard interface for its macro buttons; the
        // MX Master 3S layout is the one read from a real mouse over Bluetooth LE; Apple's Magic
        // Trackpad 2 and Magic Mouse 2 report the Bluetooth SIG company ID (PIDs from Linux hid-ids.h).
        add(0x046D, 0xC08B, "G502 HERO Gaming Mouse", manufacturer: "Logitech", transport: "USB", location: 0x0042_0000,
            [[.mouse], [.keyboard, .consumer]])
        add(0x046D, 0xB034, "MX Master 3S", manufacturer: "Logitech", serial: "e4-1a-2c-00-00-04", transport: "Bluetooth Low Energy",
            battery: 80, [[.mouse, .pointer, UsagePair(0xFF43, 0x0202)]])
        add(0x004C, 0x0265, "Magic Trackpad", manufacturer: "Apple Inc.", serial: "f0-b3-ec-00-00-05", transport: "Bluetooth",
            battery: 58, [[.mouse, .pointer]])
        add(0x004C, 0x0269, "Magic Mouse", manufacturer: "Apple Inc.", serial: "f0-b3-ec-00-00-06", transport: "Bluetooth",
            battery: 73, [[.mouse, .pointer]])

        // The MacBook's own keyboard and trackpad (as read on a real machine).
        add(0x05AC, 0x0343, "Apple Internal Keyboard / Trackpad", manufacturer: "Apple Inc.", serial: "SIMINTERNAL0001",
            transport: "SPI", version: 0x0352, [[.keyboard], [.mouse, .pointer, UsagePair(0xFF00, 0x25)]])
        return all
    }()

    public static var devices: [KeyboardDevice] { DeviceGrouper.group(interfaces) }
}
