// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KimlikTarayici",
    defaultLocalization: "en",
    platforms: [.macOS("27.0")],
    targets: [
        .target(name: "KimlikCore"),
        .executableTarget(
            name: "KimlikTarayici", dependencies: ["KimlikCore"],
            // String Catalogs; build.command copies the compiled .lproj folders into the app bundle.
            resources: [.process("Resources")]
        ),
        .testTarget(name: "KimlikCoreTests", dependencies: ["KimlikCore"], resources: [.copy("Fixtures")]),
        .testTarget(name: "KimlikTarayiciTests", dependencies: ["KimlikTarayici"]),
    ]
)
