// swift-tools-version: 6.2
import PackageDescription

// UI-free core: domain models, the API client and the data layer. Builds for macOS too, so
// `swift test` runs it on the host without a simulator.
let package = Package(
    name: "HydraKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "HydraModel", targets: ["HydraModel"]),
        .library(name: "HydraNetwork", targets: ["HydraNetwork"]),
        .library(name: "HydraData", targets: ["HydraData"]),
    ],
    targets: [
        .target(name: "HydraModel", resources: [.process("Resources")]),
        .target(name: "HydraNetwork"),
        .target(name: "HydraData", dependencies: ["HydraModel", "HydraNetwork"], resources: [.process("Resources")]),
        .testTarget(name: "HydraModelTests", dependencies: ["HydraModel"]),
        .testTarget(
            name: "HydraNetworkTests",
            dependencies: ["HydraNetwork"],
            resources: [.copy("Fixtures")]
        ),
        .testTarget(
            name: "HydraDataTests",
            dependencies: ["HydraData", "HydraNetwork", "HydraModel"],
            resources: [.copy("Fixtures")]
        ),
    ]
)
