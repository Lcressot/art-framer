// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ArtFramer",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FramerCore", targets: ["FramerCore"]),
        .executable(name: "ArtFramer", targets: ["ArtFramer"]),
        .executable(name: "artframe", targets: ["artframe"]),
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
    ],
    targets: [
        .target(name: "FramerCore"),
        .executableTarget(
            name: "ArtFramer",
            dependencies: ["FramerCore"]
        ),
        .executableTarget(
            name: "artframe",
            dependencies: [
                "FramerCore",
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .testTarget(
            name: "FramerCoreTests",
            dependencies: ["FramerCore"]
        ),
    ]
)
