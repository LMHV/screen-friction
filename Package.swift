// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ScreenFriction",
    platforms: [
        .macOS(.v26),
        .iOS(.v26),
    ],
    products: [
        .library(
            name: "ScreenFriction",
            targets: ["ScreenFriction"]
        ),
    ],
    targets: [
        .target(
            name: "ScreenFriction",
            path: "ScreenFriction",
            exclude: ["App", "UI", "Resources"],
            sources: ["Core", "Intents"],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
        .testTarget(
            name: "ScreenFrictionTests",
            dependencies: ["ScreenFriction"],
            path: "ScreenFrictionTests",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
