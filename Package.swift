// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Muschel",
    platforms: [.macOS("26.0")],
    targets: [
        .target(name: "BudsKit", linkerSettings: [.linkedFramework("IOBluetooth")]),
        .target(name: "BudsUI"),
        .executableTarget(name: "Muschel", dependencies: ["BudsKit", "BudsUI"]),
        .executableTarget(name: "Pictures", dependencies: ["BudsUI"], swiftSettings: [.swiftLanguageMode(.v6)]),
        .executableTarget(name: "BudsProbe", dependencies: ["BudsKit"]),
        .testTarget(name: "BudsKitTests", dependencies: ["BudsKit"]),
    ],
    swiftLanguageModes: [.v5]
)
