import AppKit
import SwiftUI

@main
struct KimlikTarayiciApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()

    var body: some Scene {
        Window("ID Scanner", id: "main") {
            ContentView()
                .environment(state)
        }
        .defaultSize(width: 1100, height: 660)
        .windowResizability(.contentMinSize)
        // No title bar chrome: the top bar's glass controls sit next to the traffic lights.
        .windowStyle(.hiddenTitleBar)
        .commands {
            AppCommands()
            HelpCommands()
        }

        Window("ID Scanner Help", id: HelpView.windowID) {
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
