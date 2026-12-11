// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "MistCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MistCore",
            targets: ["MistCore"]
        )
    ],
    targets: [
        .target(
            name: "MistCore",
            path: "Sources/MistCore",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "MistCoreTests",
            dependencies: ["MistCore"],
            path: "Tests/MistCoreTests"
        )
    ]
)
