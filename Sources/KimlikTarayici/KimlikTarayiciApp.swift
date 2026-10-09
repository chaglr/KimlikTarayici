import AppKit
import SwiftUI

@main
struct KimlikTarayiciApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()
    @State private var guide = GuideState()

    var body: some Scene {
        Window("Beam Scan", id: "main") {
            ContentView()
                .environment(state)
                .environment(guide)
        }
        .defaultSize(width: 1100, height: 660)
        // Opens at the default size every time instead of restoring a stale, smaller frame from last quit.
        .restorationBehavior(.disabled)
        .defaultWindowPlacement { _, _ in
            WindowPlacement(size: CGSize(width: 1100, height: 660))
        }
        .windowResizability(.contentMinSize)
        // No title bar chrome: the top bar's glass controls sit next to the traffic lights.
        .windowStyle(.hiddenTitleBar)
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
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
