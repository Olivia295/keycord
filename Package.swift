// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Keycord",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Keycord", targets: ["KeycordApp"]),
        // Not "keycord": on a case-insensitive disk it would overwrite the app's "Keycord" binary.
        .executable(name: "keycordctl", targets: ["keycordctl"]),
    ],
    targets: [
        .target(
            name: "KeycordCore",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .executableTarget(
            name: "KeycordApp",
            dependencies: ["KeycordCore"]
        ),
        .executableTarget(
            name: "keycordctl",
            dependencies: ["KeycordCore"]
        ),
        .testTarget(
            name: "KeycordCoreTests",
            dependencies: ["KeycordCore"]
        ),
    ],
    swiftLanguageModes: [.v5]
)
