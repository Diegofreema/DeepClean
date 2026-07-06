// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MemManagerKit",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "MemManagerKit", targets: ["MemManagerKit"]),
        .executable(name: "memstat", targets: ["memstat"]),
        .executable(name: "MemManagerHelper", targets: ["MemManagerHelper"]),
        .executable(name: "spikectl", targets: ["spikectl"]),
        .executable(name: "MemManagerApp", targets: ["MemManagerApp"]),
    ],
    targets: [
        // Thin C shim over the Mach/sysctl calls that are awkward to express in Swift.
        .target(name: "CSystemStats"),
        // Public Swift API: models + readers.
        .target(name: "MemManagerKit", dependencies: ["CSystemStats"]),
        // Verification CLI: prints the memory breakdown so it can be diffed against `vm_stat`.
        .executableTarget(name: "memstat", dependencies: ["MemManagerKit"]),
        // XPC protocol + client shared between the app and the privileged helper.
        .target(name: "HelperShared"),
        // The privileged helper daemon (runs as root via SMAppService.daemon).
        .executableTarget(name: "MemManagerHelper", dependencies: ["HelperShared"]),
        // Spike CLI: registers the daemon and drives it over XPC (register/status/purge).
        .executableTarget(name: "spikectl", dependencies: ["HelperShared"]),
        // The SwiftUI app (Phase 2): live memory observability + honest Free Up Memory.
        .executableTarget(
            name: "MemManagerApp",
            dependencies: ["MemManagerKit", "HelperShared"]
        ),
        .testTarget(name: "MemManagerKitTests", dependencies: ["MemManagerKit"]),
    ]
)
