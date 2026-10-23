import SwiftUI

/// Picks the window's interface. Both read the same `AppState`; on the Mac the choice is the "Interface" setting, on
/// iPhone and iPad there is only the glass one.
struct RootView: View {
    #if os(macOS)
    @AppStorage(InterfaceStyle.defaultsKey) private var style = InterfaceStyle.default

    var body: some View {
        switch style {
        case .classic: ContentView()
        case .glass: GlassRootView()
        }
    }
    #else
    var body: some View { GlassRootView() }
    #endif
}
