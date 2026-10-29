import Foundation
import Testing
@testable import KimlikTarayici

// Behaviour: the Shortcuts scan fails with a clear message when no scanner was ever chosen, before any network
// request; and the page PDF is nil while nothing is on the page.

@MainActor
@Test func shortcutsScanWithoutRememberedScannerFails() async throws {
    let suite = "CardScanJobTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let error = await #expect(throws: CardScanError.self) { try await CardScanJob.run(defaults: defaults) }
    #expect(error?.message.contains("scanner") == true)
}

@MainActor
@Test func pagePDFIsNilForAnEmptyPage() async throws {
    let suite = "CardScanJobTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let export = ExportService(deck: CardDeck(board: board, settings: settings), settings: settings, board: board)
    #expect(try await export.pagePDF() == nil)
}
