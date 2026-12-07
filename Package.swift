// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Steadio",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SteadioCore", targets: ["SteadioCore"]),
        .executable(name: "steadio", targets: ["steadio"]),
        .executable(name: "SteadioApp", targets: ["SteadioApp"]),
    ],
    dependencies: [
        // In-app updates (S-72). Only the app uses it.
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        // Everything Steadio decides and does, independent of any UI.
        .target(
            name: "SteadioCore",
            linkerSettings: [.linkedFramework("CoreAudio")]
        ),
        // Command-line tool for inspecting and driving the audio system.
        .executableTarget(
            name: "steadio",
            dependencies: ["SteadioCore"]
        ),
        // The menu bar app. scripts/bundle-app.sh wraps it into Steadio.app.
        .executableTarget(
            name: "SteadioApp",
            dependencies: ["SteadioCore", .product(name: "Sparkle", package: "Sparkle")]
        ),
        .testTarget(
            name: "SteadioCoreTests",
            dependencies: ["SteadioCore"]
        ),
    ]
)
