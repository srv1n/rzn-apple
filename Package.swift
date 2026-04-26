// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "RznApple",
    platforms: [
        .macOS(.v26)
    ],
    products: [
        .executable(name: "rzn-apple-foundation", targets: ["RznAppleFoundation"]),
        .library(name: "RznAppleFoundationCore", targets: ["RznAppleFoundationCore"])
    ],
    targets: [
        .target(name: "RznAppleFoundationCore"),
        .executableTarget(
            name: "RznAppleFoundation",
            dependencies: ["RznAppleFoundationCore"]
        ),
        .testTarget(
            name: "RznAppleFoundationCoreTests",
            dependencies: ["RznAppleFoundationCore"]
        )
    ]
)
