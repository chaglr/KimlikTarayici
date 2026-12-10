import Foundation
import BeamScanCore

/// Every UserDefaults key the app uses.
enum DefaultsKey: String {
    case scanner, manualAddress, lastScannerURL
    /// Calibrated `ScannerProfile`s by scanner UUID.
    case scannerProfiles
    case brightness, contrast
    case dpi, color, scanIntent, arrangement, fileSizeLimit
    case useAppleIntelligence, recognizeDocuments, suggestFileNames, warnExpired, learnedDocumentTypes
    case searchablePDF
    case lastExportFolder
    case saveRawScans
    case blackAndWhite
    case paper, fillsPage
}

extension UserDefaults {
    func set(_ value: Any?, for key: DefaultsKey) { set(value, forKey: key.rawValue) }
    /// A URL is not a property list: through `Any` it raised and ended the app after every saved PDF.
    func set(_ url: URL?, for key: DefaultsKey) { set(url, forKey: key.rawValue) }
    func object(for key: DefaultsKey) -> Any? { object(forKey: key.rawValue) }
    func string(for key: DefaultsKey) -> String? { string(forKey: key.rawValue) }
    func url(for key: DefaultsKey) -> URL? { url(forKey: key.rawValue) }
    func bool(for key: DefaultsKey) -> Bool { bool(forKey: key.rawValue) }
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
    /// Saved, shared and printed PDFs in gray; recognition still reads the colour scans.
    var blackAndWhite: Bool { didSet { defaults.set(blackAndWhite, for: .blackAndWhite) } }
    /// Encrypts saved and shared PDFs when not empty. Held in memory only: never stored, never logged.
    var pdfPassword = ""
    /// What the copy is for ("Copy only for …"); burned into every card image when not empty. Held in memory only.
    var watermarkText = ""
    /// The mark drawn into the cards: the text and today's date, or empty for none.
    var watermark: String {
        let text = watermarkText.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? "" : text + " · " + Date.now.formatted(date: .numeric, time: .omitted)
    }

    @ObservationIgnored private var adoptingResolution = false
    var dpi: Int { didSet { if !adoptingResolution { defaults.set(dpi, forKey: key(.dpi)) } } }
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
        fillsPage = defaults.bool(forKey: key(.fillsPage))
    }
    /// Paper the card pages are laid out, saved and printed on.
    var paper: Paper { didSet { defaults.set(paper.rawValue, for: .paper) } }
    var arrangement: Arrangement { didSet { defaults.set(arrangement.rawValue, for: .arrangement) } }
    /// Cards, pages or photos enlarged to fill the paper instead of kept at real size; kept per kind of page, so an
    /// enlarged photo never turns the next ID copy into one that is not real size.
    var fillsPage: Bool { didSet { defaults.set(fillsPage, forKey: key(.fillsPage)) } }
    var fileSizeLimit: FileSizeLimit { didSet { defaults.set(fileSizeLimit.rawValue, for: .fileSizeLimit) } }

    /// Scan resolution used until the user picks one, and preferred when the scanner offers a different set.
    static let defaultDPI = 300
    /// "%100" in Turkish, "100 %" in German: printing and saving always use real size. Formatted in the app's
    /// language, not the system region: an English UI on a Turkish Mac read "Print (%100)".
    static var fullScale: String {
        1.0.formatted(.percent.locale(Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en")))
    }

    private let defaults: UserDefaults

    /// Which page settings can change the output now. Irrelevant ones are hidden, not reset.
    struct PageOptions: Equatable, Sendable {
        /// Arrangement only matters when a page can hold more than one side.
        let showsLayout: Bool

        /// - Parameters:
        ///   - mode: Single mode saves what is in the deck; batch mode can add any number of cards.
        ///   - sideCount: Loaded sides (front and back) on the page.
        init(mode: ScanMode, sideCount: Int) {
            showsLayout = mode == .multi || sideCount > 1
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        searchablePDF = defaults.object(for: .searchablePDF) as? Bool ?? true
        blackAndWhite = defaults.bool(for: .blackAndWhite)
        brightness = defaults.object(for: .brightness) as? Int
        contrast = defaults.object(for: .contrast) as? Int
        dpi = defaults.object(for: .dpi) as? Int ?? Self.defaultDPI
        color = ScanColor(rawValue: defaults.string(for: .color) ?? "") ?? .color
        scanIntent = ScanIntent(rawValue: defaults.string(for: .scanIntent) ?? "") ?? .automatic
        arrangement = Arrangement(rawValue: defaults.string(for: .arrangement) ?? "") ?? .automatic
        fillsPage = defaults.bool(for: .fillsPage)
        paper = Paper(rawValue: defaults.string(for: .paper) ?? "") ?? .default(for: .current)
        fileSizeLimit = FileSizeLimit(rawValue: defaults.object(for: .fileSizeLimit) as? Int ?? -1) ?? .twoMB
    }

    /// A scanner's temporary fallback must not replace the user's per-mode preference.
    func adopt(resolutions: [Int]) {
        guard !resolutions.isEmpty else { return }
        let preferred = defaults.object(forKey: key(.dpi)) as? Int ?? group.preset.dpi
        adoptingResolution = true
        defer { adoptingResolution = false }
        dpi = resolutions.contains(preferred) ? preferred
            : resolutions.min { abs($0 - Self.defaultDPI) < abs($1 - Self.defaultDPI) } ?? Self.defaultDPI
    }
}
