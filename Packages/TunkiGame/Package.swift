// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TunkiGame",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: [
        .library(name: "TunkiEngine", targets: ["TunkiEngine"]),
        .library(name: "TunkiGameplay", targets: ["TunkiGameplay"]),
        .executable(name: "TunkiMac", targets: ["TunkiMac"]),
    ],
    targets: [
        // Platform-neutral engine: tile physics, animation, parallax, camera, input.
        .target(name: "TunkiEngine"),
        // Game rules, entities, levels and the sprites they use.
        .target(name: "TunkiGameplay", dependencies: ["TunkiEngine"], resources: [.copy("Resources")]),
        // macOS window for play-testing; `--shot` renders headless screenshots.
        .executableTarget(name: "TunkiMac", dependencies: ["TunkiGameplay"]),
        .testTarget(name: "TunkiEngineTests", dependencies: ["TunkiEngine"]),
    ]
)
