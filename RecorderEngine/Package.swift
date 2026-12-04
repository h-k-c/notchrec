// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RecorderEngine",
    defaultLocalization: "en",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "RecorderEngine", targets: ["RecorderEngine"]),
        .executable(name: "recordtest", targets: ["recordtest"]),
        .executable(name: "NotchRecApp", targets: ["NotchRecApp"])
    ],
    dependencies: [
        // Auto-update. Sparkle ships a prebuilt xcframework for SwiftPM.
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.6.0")
    ],
    targets: [
        .target(
            name: "RecorderEngine",
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "recordtest",
            dependencies: ["RecorderEngine"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "NotchRecApp",
            dependencies: [
                "RecorderEngine",
                .product(name: "Sparkle", package: "Sparkle")
            ],
            resources: [.process("en.lproj"), .process("zh-Hans.lproj")],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .testTarget(
            name: "RecorderEngineTests",
            dependencies: ["RecorderEngine"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
