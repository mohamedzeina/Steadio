// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Steadio",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "SteadioCore", targets: ["SteadioCore"]),
        .executable(name: "steadio", targets: ["steadio"]),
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
        .testTarget(
            name: "SteadioCoreTests",
            dependencies: ["SteadioCore"]
        ),
    ]
)
