import Foundation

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
    #endif
}
