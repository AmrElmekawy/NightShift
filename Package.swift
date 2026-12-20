// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MixHub",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MixHubCore",
            targets: ["MixHubCore"]
        ),
        .executable(
            name: "MixHubApp",
            targets: ["MixHubApp"]
        )
    ],
    targets: [
        .target(
            name: "MixHubCore",
            path: "Sources/MixHubCore"
        ),
        .executableTarget(
            name: "MixHubApp",
            dependencies: ["MixHubCore"],
            path: "Sources/MixHubApp",
            resources: [
                .process("Resources")
            ]
        ),
        .testTarget(
            name: "MixHubAppTests",
            dependencies: ["MixHubApp", "MixHubCore"]
        ),
        .testTarget(
            name: "MixHubCoreTests",
            dependencies: ["MixHubCore"],
            path: "Tests/MixHubCoreTests"
        )
    ]
)
