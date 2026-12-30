// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Holdfast",
    platforms: [.macOS("27.0")],
    dependencies: [],
    targets: [
        .target(name: "HoldfastCore", resources: [.embedInCode("sitepacks.json")]),
        .target(name: "HoldfastClient", dependencies: ["HoldfastCore", "HoldfastStatus"]),
        .target(name: "HoldfastStatus", dependencies: ["HoldfastCore"]),
        // Brave's helper. It must never depend on HoldfastClient, which knows how to reach the service.
        .executableTarget(name: "holdfast-bridge", dependencies: ["HoldfastCore", "HoldfastStatus"]),
        .executableTarget(name: "holdfastd", dependencies: ["HoldfastCore"]),
        .executableTarget(name: "holdfast", dependencies: ["HoldfastCore", "HoldfastClient", "HoldfastStatus"]),
        .executableTarget(name: "HoldfastApp", dependencies: ["HoldfastCore", "HoldfastClient", "HoldfastStatus"]),
        // Edits a copy over and over, so a test can kill it midway. Never installed.
        .executableTarget(name: "EditLoop", dependencies: ["HoldfastCore"], path: "Tests/EditLoop"),
        // Calls a test service, well and badly. Never installed.
        .executableTarget(name: "Caller", dependencies: ["HoldfastCore", "HoldfastClient"], path: "Tests/Caller"),
        // Tries what the service's limits should refuse. Never installed.
        .executableTarget(name: "Probe", path: "Tests/Probe"),
        .testTarget(name: "HoldfastTests", dependencies: ["HoldfastCore", "HoldfastClient", "HoldfastStatus", "holdfastd", "holdfast", "HoldfastApp", "EditLoop", "Caller", "Probe"]),
    ]
)
