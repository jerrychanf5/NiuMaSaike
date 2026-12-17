// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NiuMaSaike",
    defaultLocalization: "zh-Hans",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "NiuMaCore", targets: ["NiuMaCore"]),
        .executable(name: "niumasaike-cli", targets: ["NiuMaCLI"]),
        .executable(name: "NiuMaSaike", targets: ["NiuMaApp"])
    ],
    targets: [
        .target(
            name: "NiuMaCore",
            path: "Sources/NiuMaCore",
            linkerSettings: [
                .linkedFramework("CoreGraphics"),
                .linkedFramework("CoreText"),
                .linkedFramework("ImageIO"),
                .linkedFramework("Vision"),
                .linkedFramework("Security"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .executableTarget(
            name: "NiuMaCLI",
            dependencies: ["NiuMaCore"],
            path: "Sources/NiuMaCLI"
        ),
        .executableTarget(
            name: "NiuMaApp",
            dependencies: ["NiuMaCore"],
            path: "Sources/NiuMaApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit"),
                .linkedFramework("CoreGraphics"),
                .linkedFramework("Vision"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "NiuMaCoreTests",
            dependencies: ["NiuMaCore"],
            path: "Tests/NiuMaCoreTests"
        )
    ]
)
