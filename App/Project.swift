import ProjectDescription

// Generates App/BeamScan.xcodeproj: `cd App && tuist generate`. The app code is the local package one directory up;
// the String Catalogs are added here too, because the app looks its texts up in the main bundle.
let project = Project(
    name: "BeamScan",
    targets: [
        .target(
            name: "BeamScan",
            destinations: [.iPhone],
            product: .app,
            bundleId: "local.kimliktarayici.app",
            deploymentTargets: .iOS("27.0"),
            infoPlist: .extendingDefault(with: [
                "CFBundleDisplayName": "Beam Scan",
                "CFBundleShortVersionString": "3.1",
                "CFBundleVersion": "4",
                "UILaunchScreen": [:],
                "NSLocalNetworkUsageDescription":
                    "Local network access is needed to find the scanner on the same network and scan from its glass.",
                "NSBonjourServices": ["_uscan._tcp", "_uscans._tcp"],
                "NSAppTransportSecurity": ["NSAllowsLocalNetworking": true],
                "ITSAppUsesNonExemptEncryption": false,
                "CFBundleAllowMixedLocalizations": true,
                "CFBundleLocalizations": ["tr", "de", "en", "fr", "es", "it", "nl", "pl"],
                "UISupportedInterfaceOrientations": ["UIInterfaceOrientationPortrait"],
            ]),
            sources: ["Sources/**"],
            resources: [
                "../Sources/KimlikTarayici/Resources/**",
                "../Resources/AppIcon.icon",
            ],
            dependencies: [.external(name: "KimlikTarayici")],
            settings: .settings(base: [
                "ASSETCATALOG_COMPILER_APPICON_NAME": "AppIcon",
                "SWIFT_VERSION": "6.0",
                "TARGETED_DEVICE_FAMILY": "1",
            ])
        ),
    ]
)
