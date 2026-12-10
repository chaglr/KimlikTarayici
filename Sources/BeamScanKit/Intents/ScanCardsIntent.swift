import AppIntents
import UniformTypeIdentifiers

/// Shortcuts and Siri: every card on the glass, fronts only, on one page PDF made with the saved output settings.
struct ScanCardsIntent: AppIntent {
    static let title: LocalizedStringResource = "Scan Cards to PDF"
    static let description = IntentDescription("Scans the cards on the glass of the remembered scanner and returns them on one page PDF.")

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> {
        let result = try await CardScanJob.run()
        return .result(value: IntentFile(data: result.data, filename: result.fileName + ".pdf", type: .pdf))
    }
}

struct BeamScanShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ScanCardsIntent(),
            // shortcut: phrases stay English until an AppShortcuts.xcstrings catalog is added.
            phrases: ["Scan cards with \(.applicationName)"],
            shortTitle: "Scan Cards to PDF",
            systemImageName: "doc.viewfinder"
        )
    }
}

/// Lets an app target that links this library pick up its intents (`includedPackages`).
public struct BeamScanIntents: AppIntentsPackage {}
