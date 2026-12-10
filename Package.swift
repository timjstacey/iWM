// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "iWM",
    platforms: [.macOS(.v26)],
    targets: [
        // Pure core: Foundation and CoreGraphics only. No AppKit, AX, Carbon or SkyLight.
        .target(name: "IWMCore"),
        // Platform glue: AppKit, AX, Carbon, SkyLight. Checked by hand runs.
        .executableTarget(name: "iwm", dependencies: ["IWMCore"]),
        .testTarget(name: "IWMCoreTests", dependencies: ["IWMCore"], resources: [.copy("Fixtures")]),
    ]
)
