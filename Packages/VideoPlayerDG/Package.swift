// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "VideoPlayerDG",
    platforms: [
        .iOS(.v18)
    ],
    products: [
        // Products define the executables and libraries a package produces, making them visible to other packages.
        .library(
            name: "VideoPlayerDG",
            targets: ["PlayerCore", "AdsCore", "PlayerCoordinator", "PlayerEngineAVKit"]
        ),
    ],
    targets: [
        .target(
            name: "PlayerCore",
            dependencies: []
        ),
        .target(
            name: "AdsCore",
            dependencies: []
        ),
        .target(
            name: "PlayerCoordinator",
            dependencies: ["PlayerCore", "AdsCore"]
        ),
        .target(
            name: "PlayerEngineAVKit",
            dependencies: ["PlayerCore"]
        ),
        .testTarget(
            name: "PlayerCoordinatorTests",
            dependencies: ["PlayerCoordinator"]
        )
    ],
    swiftLanguageModes: [.v6]
)
