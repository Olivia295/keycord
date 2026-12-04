import Foundation
import KeycordCore

func hex(_ b: [UInt8]) -> String { b.map { String(format: "%02X", $0) }.joined(separator: " ") }

func printDevices(simulated: Bool = false) {
    let devices = simulated ? SimulatedDevices.devices : DeviceMonitor.snapshot()
    if devices.isEmpty { print("No keyboards found."); return }
    if simulated { print("Simulated devices (not connected):\n") }
    for d in devices {
        print("● \(d.name)  [\(d.brand)]  \(d.kind.title.lowercased())\(d.kind.countsByDefault ? "" : ", not counted by default")\(d.kind == .keyboard && d.hasPointer ? " + pointer" : "")")
        print("   id         \(d.id)")
        print("   vid:pid    \(d.vidpid)   transport \(d.transport.rawValue)   firmware \(d.firmwareString ?? "-")")
        if let b = d.battery { print("   battery    \(b)%") }
        let caps = d.capabilities.map(\.rawValue).sorted()
        print("   caps       \(caps.isEmpty ? "-" : caps.joined(separator: ", "))")
        for i in d.interfaces {
            print("     iface \(i.registryID)  \(i.usages.map(\.description).joined(separator: ","))  in=\(i.maxInputReportSize) feat=\(i.maxFeatureReportSize)")
        }
    }
}

func wooting() throws -> (KeyboardDevice, WootingClient) {
    guard let d = DeviceMonitor.snapshot().first(where: { $0.capabilities.contains(.wootingProfiles) }),
          let cfg = d.wootingConfigInterface else { throw HIDError.notFound("no Wooting keyboard connected") }
    return (d, try WootingClient(configInterfaceID: cfg.id, multiReport: cfg.multiReport))
}

let args = Array(CommandLine.arguments.dropFirst())
do {
    switch args.first {
    case nil, "probe":
        printDevices(simulated: args.contains("--simulate"))
    case "senders":
        // Which event services name which pointing device (CGEvent field 87).
        for d in DeviceMonitor.snapshot() where d.kind.isPointer || d.hasPointer {
            let ids = d.interfaces.filter { DeviceCatalog.isPointer(usages: Set($0.usages)) }
                .flatMap { HIDRegistry.descendants(of: $0.registryID) }
            print("● \(d.name)  \(ids.count) services")
            print("   " + ids.map { String($0, radix: 16) }.joined(separator: " "))
        }
    case "wooting-raw":
        let (d, client) = try wooting()
        let cmd = WootingProtocol.Command(rawValue: UInt8(args.dropFirst().first ?? "11") ?? 11) ?? .getCurrentProfileIndex
        let r = try client.transact(cmd)
        print("\(d.name) cmd \(cmd.rawValue) -> \(r.count) bytes")
        print(hex(Array(r.prefix(32))))
    case "profile":
        let (d, client) = try wooting()
        if let n = args.dropFirst().first, let idx = Int(n) {
            let before = try client.currentProfile()
            let after = try client.activateProfile(idx)
            print("\(d.name): profile \(before) -> \(after)")
            if after != idx { print("MISMATCH: requested \(idx)"); exit(2) }
        } else {
            print("\(d.name): profile \(try client.currentProfile())")
        }
    case "analog-raw":
        // Read the Wooting analog interface (usage page 0xFF53) for N seconds and report what arrives.
        guard let d = DeviceMonitor.snapshot().first(where: { DeviceCatalog.isWooting(vendorID: $0.vendorID) }) else {
            throw HIDError.notFound("no Wooting keyboard connected")
        }
        let ids = DeviceMonitor.allInterfaces(vendorID: d.vendorID, productID: d.productID, usagePage: 0xFF53)
        guard let iface = ids.first else { throw HIDError.notFound("no 0xFF53 analog interface") }
        let seconds = Double(args.dropFirst().first ?? "3") ?? 3
        let ch = try HIDChannel(registryEntryID: iface)
        var n = 0, nonZero = 0
        var sample: [UInt8] = []
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let r = try? ch.receive(timeout: 0.2) {
                n += 1
                if r.contains(where: { $0 != 0 }) { nonZero += 1; if sample.isEmpty { sample = r } }
            }
        }
        print("analog iface \(iface): \(n) reports in \(seconds)s, \(nonZero) non-zero")
        if !sample.isEmpty { print(hex(Array(sample.prefix(32)))) }
    default:
        print("usage: keycord [probe | profile [0-3] | wooting-raw <cmd>]")
    }
} catch {
    print("error: \(error)")
    exit(1)
}
