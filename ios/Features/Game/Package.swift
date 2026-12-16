// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "GameFeature",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "GameFeature", targets: ["GameFeature"]),
    ],
    dependencies: [
        .package(path: "../../Packages/HydraKit"),
        .package(path: "../../Packages/HydraDesign"),
    ],
    targets: [
        .target(
            name: "GameFeature",
            dependencies: [
                .product(name: "HydraModel", package: "HydraKit"),
                .product(name: "HydraData", package: "HydraKit"),
                .product(name: "HydraDesign", package: "HydraDesign"),
                .product(name: "HydraUI", package: "HydraDesign"),
            ]
        ),
        .testTarget(name: "GameFeatureTests", dependencies: ["GameFeature"]),
    ]
)
