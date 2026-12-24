// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "pulse-host",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "HostCore"),
        .executableTarget(name: "pulse-host", dependencies: ["HostCore"]),
        .testTarget(name: "HostCoreTests", dependencies: ["HostCore"]),
    ],
    swiftLanguageModes: [.v5]
)
