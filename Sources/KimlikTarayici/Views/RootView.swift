import SwiftUI

/// Picks the window's interface. Both read the same `AppState`; the choice is the "Interface" setting.
struct RootView: View {
    @AppStorage(InterfaceStyle.defaultsKey) private var style = InterfaceStyle.default

    var body: some View {
        switch style {
        case .classic: ContentView()
        case .glass: GlassRootView()
        }
    }
}
