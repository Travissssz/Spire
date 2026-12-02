// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MyTab",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "MyTab", targets: ["MyTabApp"]),
    ],
    targets: [
        // Pure audio maths. No Core Audio calls, so everything here is unit tested.
        .target(name: "Mixer"),
        // Core Audio wrappers for process taps and aggregate devices.
        .target(name: "AudioCore", dependencies: ["Mixer"]),
        // Reads Claude Code's local session and transcript files.
        .target(name: "ClaudeTracker"),
        // Menu bar app shell. Wiring only.
        .executableTarget(name: "MyTabApp", dependencies: ["AudioCore", "Mixer", "ClaudeTracker"]),
        // Developer tool for checking modules from the terminal.
        .executableTarget(name: "mytab-debug", dependencies: ["ClaudeTracker"]),
        .testTarget(name: "MixerTests", dependencies: ["Mixer"]),
        .testTarget(name: "AudioCoreTests", dependencies: ["AudioCore"]),
        .testTarget(name: "ClaudeTrackerTests", dependencies: ["ClaudeTracker"]),
    ]
)
