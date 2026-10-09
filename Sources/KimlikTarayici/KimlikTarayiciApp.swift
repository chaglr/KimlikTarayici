import AppKit
import SwiftUI

@main
struct KimlikTarayiciApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var state = AppState()

    var body: some Scene {
        Window("Kimlik Tarayıcı", id: "main") {
            ContentView()
                .environment(state)
        }
        .defaultSize(width: 1100, height: 660)
        .windowResizability(.contentMinSize)
        // Mint look: no title bar chrome, only the traffic lights over the black canvas.
        .windowStyle(.hiddenTitleBar)
        .commands { AppCommands() }

        Settings {
            SettingsView()
                .environment(state)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
