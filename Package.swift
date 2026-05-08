// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SignaKitFlags",
    platforms: [
        .iOS(.v16),
        .macOS(.v13),
        .tvOS(.v16),
        .watchOS(.v9),
    ],
    products: [
        .library(
            name: "SignaKitFlags",
            targets: ["SignaKitFlags"]
        ),
    ],
    targets: [
        .target(
            name: "SignaKitFlags",
            path: "Sources/SignaKitFlags"
        ),
        .testTarget(
            name: "SignaKitFlagsTests",
            dependencies: ["SignaKitFlags"],
            path: "Tests/SignaKitFlagsTests"
        ),
    ]
)
