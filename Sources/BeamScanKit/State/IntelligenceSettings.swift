import Foundation
import BeamScanCore

@MainActor
@Observable
final class IntelligenceSettings {
    static let shared = IntelligenceSettings()
    private let defaults: UserDefaults
    var useAppleIntelligence: Bool {
        didSet {
            defaults.set(useAppleIntelligence, for: .useAppleIntelligence)
            updateModelGate()
        }
    }
    var recognizeDocuments: Bool {
        didSet {
            defaults.set(recognizeDocuments, for: .recognizeDocuments)
            updateModelGate()
        }
    }
    var suggestFileNames: Bool { didSet { defaults.set(suggestFileNames, for: .suggestFileNames) } }
    var warnExpired: Bool { didSet { defaults.set(warnExpired, for: .warnExpired) } }
    /// Names the user gave recognised types at save ("TURKIYE CUMHURIYETI KIMLIK KARTI" becomes "Kimlik"), keyed by
    /// the recognised type's letters. Only document types: never anything about the holder.
    private(set) var learnedTypes: [String: String] { didSet { defaults.set(learnedTypes, for: .learnedDocumentTypes) } }

    var policy: RecognitionPolicy {
        RecognitionPolicy(recognizeDocuments: recognizeDocuments, useAppleIntelligence: useAppleIntelligence,
                          suggestFileNames: suggestFileNames, warnExpired: warnExpired)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        useAppleIntelligence = defaults.object(for: .useAppleIntelligence) as? Bool ?? true
        recognizeDocuments = defaults.object(for: .recognizeDocuments) as? Bool ?? true
        suggestFileNames = defaults.object(for: .suggestFileNames) as? Bool ?? true
        warnExpired = defaults.object(for: .warnExpired) as? Bool ?? true
        learnedTypes = defaults.object(for: .learnedDocumentTypes) as? [String: String] ?? [:]
        updateModelGate()
    }

    /// Called after a settings change cancelled the running recognitions, so the owner can start the missing ones again.
    var onRecognitionCancelled: (@MainActor () -> Void)?

    private func updateModelGate() {
        IntelligenceActivity.shared.reset()
        ImageProcessor.shared.cancelRecognition()
        onRecognitionCancelled?()
        ModelWarmer.shared.setEnabled(policy.useAppleIntelligence)
        if !policy.useAppleIntelligence { Task { await ModelWarmer.shared.clear() } }
    }

    func prewarm() {
        guard policy.useAppleIntelligence else { return }
        Task { await ModelWarmer.shared.prepare() }
    }

    /// `info` with the type the user taught for it, if any.
    func named(_ info: CardInfo?) -> CardInfo? {
        guard var info, let type = info.documentType,
              let learned = learnedTypes[DocumentRecognition.letters(of: type)] else { return info }
        info.documentType = learned
        return info
    }

    /// The user changed the suggested type at save; remembered when the page holds a single recognised type,
    /// so the next card of that kind gets the user's name for it.
    func learn(savedType: String, for cards: [CardEntry]) {
        let types = Set(cards.compactMap { $0.cardInfo?.documentType })
        let clean = savedType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard types.count == 1, let type = types.first, !clean.isEmpty, clean != type else { return }
        // A type already renamed once: move what it was learned from to the new name as well.
        for (key, value) in learnedTypes where value == type { learnedTypes[key] = clean }
        learnedTypes[DocumentRecognition.letters(of: type)] = clean
    }

    func report(_ info: CardInfo?, board: StatusBoard) {
        guard let info else { return }
        if policy.warnExpired, DocumentExpiry.isExpired(info.expiry), let expiry = info.expiry {
            board.expiredDocuments.insert(expiry)
        }
    }
}
