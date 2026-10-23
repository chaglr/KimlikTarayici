import SwiftUI

#if canImport(AppKit)
import AppKit
#endif

/// The app. The Mac target and the iOS target each have a thin `@main` that starts this scene graph.
public struct KimlikTarayiciApp: App {
    #if canImport(AppKit)
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    #endif
    @State private var state = AppState()
    @State private var guide = GuideState()

    public init() {}

    public var body: some Scene {
        #if os(macOS)
        macScenes
        #else
        WindowGroup {
            RootView()
                .environment(state)
                .environment(guide)
        }
        #endif
    }

    #if os(macOS)
    @SceneBuilder
    private var macScenes: some Scene {
        Window("Beam Scan", id: "main") {
            RootView()
                .environment(state)
                .environment(guide)
        }
        .defaultSize(width: 1240, height: 700)
        // Opens at the default size every time instead of restoring a stale, smaller frame from last quit.
        .restorationBehavior(.disabled)
        .defaultWindowPlacement { _, _ in
            // The glass interface opens at its normal size, which is smaller than the classic one's.
            WindowPlacement(size: InterfaceStyle.stored == .glass
                ? CGSize(width: 860, height: 620) : CGSize(width: 1240, height: 700))
        }
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .commands {
            AppCommands()
            HelpCommands(guide: guide)
        }

        Window("Beam Scan Help", id: HelpView.windowID) {
            HelpView()
        }
        .defaultSize(width: 760, height: 720)

        Settings {
            SettingsView()
                .environment(state)
        }
    }
    #endif
}

#if canImport(AppKit)
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
#endif
