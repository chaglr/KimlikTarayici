// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KimlikTarayici",
    defaultLocalization: "en",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "KimlikCore", targets: ["KimlikCore"]),
        .library(name: "KimlikTarayici", targets: ["KimlikTarayici"]),
        .executable(name: "BeamScan", targets: ["BeamScan"]),
    ],
    targets: [
        .target(name: "KimlikCore"),
        // All app code, so both the Mac executable and the Xcode iOS app can use it.
        .target(
            name: "KimlikTarayici", dependencies: ["KimlikCore"],
            // String Catalogs; build.command copies the compiled .lproj folders into the app bundle.
            resources: [.process("Resources")]
        ),
        // The Mac app's entry point: only starts `KimlikTarayiciApp`.
        .executableTarget(name: "BeamScan", dependencies: ["KimlikTarayici"], path: "Sources/KimlikTarayiciMain"),
        .testTarget(name: "KimlikCoreTests", dependencies: ["KimlikCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "KimlikTarayiciTests", dependencies: ["KimlikTarayici"]),
    ]
)
