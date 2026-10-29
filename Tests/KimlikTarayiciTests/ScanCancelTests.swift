import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

/// A scan stopped because the iPhone app went to the background says so; a plain cancel keeps the usual words.
@MainActor
@Test func cancelReasonIsTheStatusOnlyForThatScan() async throws {
    let suite = "ScanCancelTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(
        connection: ScannerConnection(defaults: defaults), settings: settings, deck: deck, board: board
    )

    func scanAndCancel(_ cancel: () -> Void) async {
        let running = Task { await scanner.run(.front, status: "") { try await Task.sleep(for: .seconds(60)) } }
        while !scanner.isScanning { await Task.yield() }
        cancel()
        await running.value
    }

    await scanAndCancel { scanner.cancelForBackground() }
    #expect(board.status == loc("Scan canceled because Beam Scan moved to the background."))
    await scanAndCancel { scanner.cancel() }
    #expect(board.status == loc("Scan canceled."))
}
