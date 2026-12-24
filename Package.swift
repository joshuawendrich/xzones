// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XZones",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure zone math, ported from PowerToys FancyZonesLib. No AppKit, so it is unit-testable.
        .target(name: "XZonesCore"),
        // The menu-bar app: event tap, Accessibility window control, overlay UI.
        .executableTarget(name: "XZones", dependencies: ["XZonesCore"]),
        .testTarget(name: "XZonesCoreTests", dependencies: ["XZonesCore"]),
    ]
)
