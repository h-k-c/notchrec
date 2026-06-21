// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RecorderEngine",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "RecorderEngine", targets: ["RecorderEngine"]),
        .executable(name: "recordtest", targets: ["recordtest"])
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
        .testTarget(
            name: "RecorderEngineTests",
            dependencies: ["RecorderEngine"],
            swiftSettings: [
                .swiftLanguageMode(.v5)
            ]
        )
    ]
)
