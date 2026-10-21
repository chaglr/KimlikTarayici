import Foundation
import KimlikCore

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
    var autoSelectTemplate: Bool { didSet { defaults.set(autoSelectTemplate, for: .autoSelectTemplate) } }
    var warnExpired: Bool { didSet { defaults.set(warnExpired, for: .warnExpired) } }

    var policy: RecognitionPolicy {
        RecognitionPolicy(recognizeDocuments: recognizeDocuments, useAppleIntelligence: useAppleIntelligence,
                          suggestFileNames: suggestFileNames, autoSelectTemplate: autoSelectTemplate, warnExpired: warnExpired)
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        useAppleIntelligence = defaults.object(for: .useAppleIntelligence) as? Bool ?? true
        recognizeDocuments = defaults.object(for: .recognizeDocuments) as? Bool ?? true
        suggestFileNames = defaults.object(for: .suggestFileNames) as? Bool ?? true
        autoSelectTemplate = defaults.object(for: .autoSelectTemplate) as? Bool ?? true
        warnExpired = defaults.object(for: .warnExpired) as? Bool ?? true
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

    func report(_ info: CardInfo?, templateSet: Bool, board: StatusBoard) {
        guard let info else { return }
        if templateSet { board.status = loc("Recognized as \(info.docType.title). Template set.") }
        if policy.warnExpired, DocumentExpiry.isExpired(info.expiry), let expiry = info.expiry {
            board.expiredDocuments.insert(expiry)
        }
    }
}
