// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "HapCutter",
    platforms: [.macOS(.v14)],
    targets: [
        // UI-free logic: probing, ffmpeg command building, process running.
        .target(name: "HapCutterCore"),
        // The app.
        .executableTarget(name: "HapCutter", dependencies: ["HapCutterCore"]),
        // CLI for testing exports (and a fallback if the UI misbehaves).
        .executableTarget(name: "hapcut", dependencies: ["HapCutterCore"]),
    ],
    swiftLanguageModes: [.v5]
)
