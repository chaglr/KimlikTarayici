import Foundation
import FoundationModels
import BeamScanCore

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// The few app-level facts the shared code needs, so AppKit and UIKit are named in this file only.
@MainActor
enum Platform {
    #if canImport(AppKit)
    static let willTerminate = NSApplication.willTerminateNotification
    static let didResignActive = NSApplication.didResignActiveNotification
    static let didBecomeActive = NSApplication.didBecomeActiveNotification
    static var isActive: Bool { NSApp.isActive }
    #else
    static let willTerminate = UIApplication.willTerminateNotification
    static let didResignActive = UIApplication.willResignActiveNotification
    static let didBecomeActive = UIApplication.didBecomeActiveNotification
    static var isActive: Bool { UIApplication.shared.applicationState == .active }

    /// The app's own page in Settings, where iOS keeps its language and permissions.
    static func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
    #endif
}

/// Words that name the device or its settings app, so the iPhone never reads "this Mac" or "System Settings".
enum PlatformText {
    /// Why Apple Intelligence can or cannot be used.
    static func intelligenceReason(_ availability: SystemLanguageModel.Availability) -> String {
        switch availability {
        case .available: loc("Apple Intelligence is ready")
        case .unavailable(.appleIntelligenceNotEnabled): intelligenceTurnedOff
        case .unavailable(.modelNotReady): loc("Apple Intelligence model is still downloading")
        default: intelligenceNotOnDevice
        }
    }

    #if os(macOS)
    static var intelligenceTurnedOff: String { loc("Apple Intelligence is turned off in System Settings") }
    static var intelligenceNotOnDevice: String { loc("Apple Intelligence is not available on this Mac") }
    static var processedOnDevice: String { loc("Processed on this Mac. Nothing leaves the device.") }
    static var staysOnDevice: String { loc("Everything stays on this Mac. Recognized text is never saved.") }
    static var openSettings: String { loc("Open System Settings") }
    static var localNetworkDenied: String {
        loc("No Local Network access: allow Beam Scan in System Settings › Privacy & Security › Local Network.")
    }
    #else
    static var intelligenceTurnedOff: String { loc("Apple Intelligence is turned off in Settings") }
    static var intelligenceNotOnDevice: String { loc("Apple Intelligence is not available on this iPhone") }
    static var processedOnDevice: String { loc("Processed on this iPhone. Nothing leaves the device.") }
    static var staysOnDevice: String { loc("Everything stays on this iPhone. Recognized text is never saved.") }
    static var openSettings: String { loc("Open Settings") }
    static var localNetworkDenied: String {
        loc("No Local Network access: allow Beam Scan in Settings › Privacy & Security › Local Network.")
    }
    #endif
}

/// Asks iOS for time to finish work that must not stop halfway, such as a PDF being written, should the app move to the
/// background meanwhile. Ends once, by `end()` or when iOS runs out of time. Does nothing on the Mac.
@MainActor
final class BackgroundTask {
    #if os(iOS)
    private var identifier = UIBackgroundTaskIdentifier.invalid
    #endif

    init(name: String) {
        #if os(iOS)
        identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
        #endif
    }

    func end() {
        #if os(iOS)
        guard identifier != .invalid else { return }
        UIApplication.shared.endBackgroundTask(identifier)
        identifier = .invalid
        #endif
    }
}
