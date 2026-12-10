import Foundation

/// Which root interface the window shows. Both read the same state; only the View layer differs, so the
/// classic interface stays available whatever happens to the glass one.
enum InterfaceStyle: String, CaseIterable, Identifiable, Sendable {
    case glass, classic

    static let defaultsKey = "interfaceStyle"
    static let `default` = InterfaceStyle.glass

    var id: Self { self }

    /// Read outside SwiftUI, for the scene's default window size.
    static var stored: InterfaceStyle {
        UserDefaults.standard.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .default
    }
}
