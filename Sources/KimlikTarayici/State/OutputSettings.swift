import Foundation
import KimlikCore

/// Every UserDefaults key the app uses.
enum DefaultsKey: String {
    case scanner, manualAddress, lastScannerURL
    case brightness, contrast
    case dpi, color, scanIntent, arrangement, sizeMode, fileSizeLimit, overflow
    case useAppleIntelligence, recognizeDocuments, suggestFileNames, autoSelectTemplate, warnExpired
    case searchablePDF
    case lastExportFolder
}

extension UserDefaults {
    func set(_ value: Any?, for key: DefaultsKey) { set(value, forKey: key.rawValue) }
    func object(for key: DefaultsKey) -> Any? { object(forKey: key.rawValue) }
    func string(for key: DefaultsKey) -> String? { string(forKey: key.rawValue) }
    func url(for key: DefaultsKey) -> URL? { url(forKey: key.rawValue) }
}

/// Scan resolution and colour, and how the cards are placed on the page and saved; persisted.
@MainActor
@Observable
final class OutputSettings {
    var brightness: Int? { didSet { defaults.set(brightness, for: .brightness) } }
    var contrast: Int? { didSet { defaults.set(contrast, for: .contrast) } }

    func resetAdjustments() {
        brightness = nil
        contrast = nil
    }

    var searchablePDF: Bool { didSet { defaults.set(searchablePDF, for: .searchablePDF) } }

    var dpi: Int { didSet { defaults.set(dpi, forKey: key(.dpi)) } }
    var color: ScanColor { didSet { defaults.set(color.rawValue, forKey: key(.color)) } }
    var scanIntent: ScanIntent { didSet { defaults.set(scanIntent.rawValue, forKey: key(.scanIntent)) } }

    /// Resolution, colour and scan mode are kept per kind of page: each is what that kind is usually scanned with.
    enum ScanGroup: String, Sendable {
        case cards, photos, documents

        init(_ mode: ScanMode) {
            switch mode {
            case .photos: self = .photos
            case .documents: self = .documents
            default: self = .cards
            }
        }

        var preset: Preset {
            switch self {
            case .cards: Preset(dpi: 300, color: .color, intent: .automatic)
            case .photos: Preset(dpi: 600, color: .color, intent: .photo)
            case .documents: Preset(dpi: 300, color: .gray, intent: .documentPage)
            }
        }
    }

    struct Preset: Sendable {
        let dpi: Int
        let color: ScanColor
        let intent: ScanIntent
    }

    private(set) var group = ScanGroup.cards

    /// The ID Cards keys stay the ones earlier versions wrote.
    private func key(_ key: DefaultsKey) -> String {
        group == .cards ? key.rawValue : "\(key.rawValue).\(group.rawValue)"
    }

    /// Loads the resolution, colour and scan mode of the page kind the mode belongs to.
    func use(_ mode: ScanMode) {
        let next = ScanGroup(mode)
        guard next != group else { return }
        group = next
        load()
    }

    private func load() {
        let preset = group.preset
        dpi = defaults.object(forKey: key(.dpi)) as? Int ?? preset.dpi
        color = ScanColor(rawValue: defaults.string(forKey: key(.color)) ?? "") ?? preset.color
        scanIntent = ScanIntent(rawValue: defaults.string(forKey: key(.scanIntent)) ?? "") ?? preset.intent
    }
    var arrangement: Arrangement { didSet { defaults.set(arrangement.rawValue, for: .arrangement) } }
    var sizeMode: SizeMode { didSet { defaults.set(sizeMode.rawValue, for: .sizeMode) } }
    var fileSizeLimit: FileSizeLimit { didSet { defaults.set(fileSizeLimit.rawValue, for: .fileSizeLimit) } }
    /// What happens to cards that do not fit one page at real size.
    var overflow: Overflow { didSet { defaults.set(overflow.rawValue, for: .overflow) } }

    /// A4 fits four ID cards (front and back) at real size.
    static let realSizeCardLimit = 4
    /// Scan resolution used until the user picks one, and preferred when the scanner offers a different set.
    static let defaultDPI = 300
    /// "%100" in Turkish, "100 %" in German: printing and saving always use real size. Formatted in the app's
    /// language, not the system region: an English UI on a Turkish Mac read "Print (%100)".
    static var fullScale: String {
        1.0.formatted(.percent.locale(Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")))
    }

    private let defaults: UserDefaults

    /// What happens to the cards beyond `realSizeCardLimit`.
    static func overflowNote(_ overflow: Overflow) -> String {
        overflow == .newPage ? loc("The rest go on the next page.") : loc("Any more are scaled down to fit.")
    }

    /// Which page settings can change the output now. Irrelevant ones are hidden, not reset.
    struct PageOptions: Equatable, Sendable {
        /// Arrangement only matters when a page can hold more than one side.
        let showsLayout: Bool
        /// Overflow only matters when more cards than fit one page can end up in the output.
        let showsOverflow: Bool

        /// - Parameters:
        ///   - mode: Single mode saves what is in the deck; batch mode can add any number of cards.
        ///   - sideCount: Loaded sides (front and back) on the page.
        ///   - cardCount: Cards with at least one side on the page.
        init(mode: ScanMode, sideCount: Int, cardCount: Int, cardLimit: Int) {
            showsLayout = mode == .multi || sideCount > 1
            showsOverflow = mode == .multi || cardCount > cardLimit
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        searchablePDF = defaults.object(for: .searchablePDF) as? Bool ?? true
        brightness = defaults.object(for: .brightness) as? Int
        contrast = defaults.object(for: .contrast) as? Int
        dpi = defaults.object(for: .dpi) as? Int ?? Self.defaultDPI
        color = ScanColor(rawValue: defaults.string(for: .color) ?? "") ?? .color
        scanIntent = ScanIntent(rawValue: defaults.string(for: .scanIntent) ?? "") ?? .automatic
        arrangement = Arrangement(rawValue: defaults.string(for: .arrangement) ?? "") ?? .automatic
        sizeMode = SizeMode(rawValue: defaults.string(for: .sizeMode) ?? "") ?? .actual
        fileSizeLimit = FileSizeLimit(rawValue: defaults.object(for: .fileSizeLimit) as? Int ?? -1) ?? .twoMB
        overflow = Overflow(rawValue: defaults.string(for: .overflow) ?? "") ?? .newPage
    }

    /// Keeps the resolution valid for the scanner: the supported value nearest 300 dpi otherwise.
    func adopt(resolutions: [Int]) {
        guard !resolutions.isEmpty, !resolutions.contains(dpi) else { return }
        dpi = resolutions.min { abs($0 - Self.defaultDPI) < abs($1 - Self.defaultDPI) } ?? Self.defaultDPI
    }
}
