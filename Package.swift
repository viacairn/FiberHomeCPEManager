// swift-tools-version: 6.0
import PackageDescription

// Pass SDKROOT to the linker as well as Clang so AppKit linked-on-or-after checks
// (e.g. macOS 26 Liquid Glass metrics) stay consistent across debug and release builds.
let uiLinkerSettings: [LinkerSetting] = Context.environment["SDKROOT"]
    .flatMap { $0.isEmpty ? nil : $0 }
    .map { sdk in
        [.unsafeFlags(["-Xclang-linker", "-isysroot", "-Xclang-linker", sdk])]
    } ?? []

let package = Package(
    name: "FiberHomeCPEManager",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "FHCPECore", targets: ["FHCPECore"]),
        .library(name: "FHCPEMUI", targets: ["FHCPEMUI"]),
        .executable(name: "FiberHomeCPEManager", targets: ["FHCPEM"]),
        .executable(name: "FiberHomeCPEManagerProbe", targets: ["FHCPEMProbe"])
    ],
    targets: [
        .target(name: "FHCPECore", resources: [.process("Resources")]),
        .target(name: "FHCPEMUI", dependencies: ["FHCPECore"], resources: [.process("Resources")]),
        .executableTarget(name: "FHCPEM", dependencies: ["FHCPECore", "FHCPEMUI"], linkerSettings: uiLinkerSettings),
        .executableTarget(name: "FHCPEMProbe", dependencies: ["FHCPECore"]),
        .testTarget(name: "FHCPECoreTests", dependencies: ["FHCPECore", "FHCPEMUI", "FHCPEM"])
    ]
)
