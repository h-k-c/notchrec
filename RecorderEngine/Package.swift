// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RecorderEngine",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "RecorderEngine", targets: ["RecorderEngine"]),
        .executable(name: "recordtest", targets: ["recordtest"]),
        .executable(name: "VideoLoomApp", targets: ["VideoLoomApp"]),
        .executable(name: "VideoLoomPlugin", targets: ["VideoLoomPlugin"])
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
            name: "VideoLoomApp",
            dependencies: ["RecorderEngine"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        ),
        .executableTarget(
            name: "VideoLoomPlugin",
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
