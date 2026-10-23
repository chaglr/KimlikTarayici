#if canImport(AppKit)
import AppKit
#endif
import Foundation

/// A language the app is translated into; `system` follows the macOS language order.
enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case system
    case turkish = "tr", german = "de", english = "en", french = "fr"
    case spanish = "es", italian = "it", dutch = "nl", polish = "pl"

    var id: Self { self }

    /// Each language is named in itself so it can be found whatever the current language is.
    /// Non-ASCII letters are escaped: the sources stay free of Turkish letters.
    var nativeName: String? {
        switch self {
        case .system: nil
        case .turkish: "T\u{FC}rk\u{E7}e"
        case .german: "Deutsch"
        case .english: "English"
        case .french: "Fran\u{E7}ais"
        case .spanish: "Espa\u{F1}ol"
        case .italian: "Italiano"
        case .dutch: "Nederlands"
        case .polish: "Polski"
        }
    }
}

/// The app's language override. Texts are looked up in `Bundle.main` (see `loc`), which reads
/// `AppleLanguages` once at launch, so a change only takes effect after a relaunch.
@MainActor
@Observable
final class LanguagePreference {
    static let defaultsKey = "AppleLanguages"

    /// The chosen language; writing it stores or clears the override.
    var selection: AppLanguage {
        didSet {
            guard selection != oldValue else { return }
            store(selection)
            needsRestart = selection != launchSelection
        }
    }
    /// The language differs from the one the app started with.
    private(set) var needsRestart = false

    private let defaults: UserDefaults
    private let launchSelection: AppLanguage

    init(defaults: UserDefaults = .standard, bundleID: String? = Bundle.main.bundleIdentifier) {
        self.defaults = defaults
        let current = Self.storedLanguage(in: defaults, bundleID: bundleID)
        selection = current
        launchSelection = current
        self.bundleID = bundleID
    }

    private let bundleID: String?

    /// Only the app's own override counts; `AppleLanguages` in the global domain is the system's order.
    private static func storedLanguage(in defaults: UserDefaults, bundleID: String?) -> AppLanguage {
        guard let bundleID,
              let codes = defaults.persistentDomain(forName: bundleID)?[defaultsKey] as? [String],
              let first = codes.first else { return .system }
        return AppLanguage.allCases.first { $0 != .system && first.hasPrefix($0.rawValue) } ?? .system
    }

    private func store(_ language: AppLanguage) {
        if language == .system {
            defaults.removeObject(forKey: Self.defaultsKey)
        } else {
            defaults.set([language.rawValue], forKey: Self.defaultsKey)
        }
    }

    /// Starts a new instance of the app and quits this one, so the new language is picked up.
    func relaunch() async {
        #if canImport(AppKit)
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        defaults.synchronize()
        do {
            _ = try await NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration)
            NSApp.terminate(nil)
        } catch {
            // The old instance keeps running; the note stays so the user can quit and reopen by hand.
        }
        #endif
    }
}
