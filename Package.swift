// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "HapCutter",
    platforms: [.macOS(.v14)],
    dependencies: [
        // In-app updates.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        // UI-free logic: probing, ffmpeg command building, process running.
        .target(name: "HapCutterCore"),
        // The app.
        .executableTarget(name: "HapCutter", dependencies: [
            "HapCutterCore",
            .product(name: "Sparkle", package: "Sparkle"),
        ]),
        // CLI for testing exports (and a fallback if the UI misbehaves).
        .executableTarget(name: "hapcut", dependencies: ["HapCutterCore"]),
        // `swift test`: unit tests for the core, plus end-to-end exports through hapcut.
        .testTarget(name: "HapCutterCoreTests", dependencies: ["HapCutterCore", "hapcut"]),
    ],
    swiftLanguageModes: [.v5]
)
