// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "PitchWingman",
    platforms: [.macOS(.v14)],
    targets: [
        // All app logic + views + the bundled deck live here so tests can import it.
        .target(
            name: "PitchWingmanCore",
            resources: [.copy("Resources/deck.json")]
        ),
        // Thin @main shell — SwiftUI App lifecycle must live in an executable.
        .executableTarget(
            name: "PitchWingman",
            dependencies: ["PitchWingmanCore"]
        ),
        .testTarget(
            name: "PitchWingmanTests",
            dependencies: ["PitchWingmanCore"]
        ),
    ]
)
