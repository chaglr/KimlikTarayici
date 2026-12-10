// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "BeamScan",
    defaultLocalization: "en",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "BeamScanCore", targets: ["BeamScanCore"]),
        .library(name: "BeamScanKit", targets: ["BeamScanKit"]),
        .executable(name: "BeamScan", targets: ["BeamScan"]),
    ],
    targets: [
        .target(name: "BeamScanCore"),
        // All app code, so both the Mac executable and the Xcode iOS app can use it.
        .target(
            name: "BeamScanKit", dependencies: ["BeamScanCore"],
            // String Catalogs; build.command copies the compiled .lproj folders into the app bundle.
            resources: [.process("Resources")]
        ),
        // The Mac app's entry point: only starts `BeamScanApp`.
        .executableTarget(name: "BeamScan", dependencies: ["BeamScanKit"]),
        .testTarget(name: "BeamScanCoreTests", dependencies: ["BeamScanCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "BeamScanKitTests", dependencies: ["BeamScanKit"]),
    ]
)
