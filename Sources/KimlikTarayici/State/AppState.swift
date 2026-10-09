import Foundation
import KimlikCore

/// Composes the app's models and holds what spans them (the scan mode, the guided next scan).
@MainActor
@Observable
final class AppState {
    let board = StatusBoard()
    let settings = OutputSettings()
    let connection = ScannerConnection()
    let templates = TemplateStore()
    let deck: CardDeck
    let scanner: ScanController
    let export: ExportService
    let batch: BatchController

    /// Single: one card at a time (guided). Batch: several cards per pass, see `BatchController`.
    var scanMode = ScanMode.single {
        didSet {
            guard scanMode == .multi, batch.session.phase == .fronts, !scanner.isScanning else { return }
            board.status = loc("Place the cards and click “Scan Fronts”.")
        }
    }

    init() {
        deck = CardDeck(board: board, settings: settings)
        scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
        export = ExportService(deck: deck, settings: settings, board: board)
        batch = BatchController(
            scanner: scanner, connection: connection, settings: settings, deck: deck, board: board, export: export
        )
    }

    var canSave: Bool { !deck.pageImages.isEmpty && !scanner.isScanning }

    func start() async {
        _ = PrivateTemp.directory
        connection.start()
        await refreshCapabilities()
    }

    func refreshCapabilities() async {
        await connection.refreshCapabilities()
        settings.adopt(resolutions: connection.resolutions)
    }

    func reconnect() async {
        await connection.reconnect()
        settings.adopt(resolutions: connection.resolutions)
    }

    /// Guided flow: scans whatever is missing next, or starts a new card when the page is complete.
    func scanNext() async {
        if let step = deck.nextStep {
            deck.selectedCardID = step.card.id
            await scanner.scan(step.side)
        } else {
            deck.addCard()
            await scanner.scan(.front)
        }
    }

    /// Several cards were found in a single-card scan: scan them all in Batch mode, fronts first.
    func scanSeveralAsBatch(_ found: SeveralCardsFound) async {
        scanner.severalCards = nil
        guard !scanner.isScanning else { return }
        scanMode = .multi
        await batch.scanFronts(reusing: found.recentPreview())
    }

    /// Several cards were found in a single-card scan: scan only the largest one, as before.
    func scanLargestOnly(_ found: SeveralCardsFound) async {
        await scanner.scanLargestOnly(found)
    }

    /// Several cards were found and the user chose neither: nothing is scanned.
    func dismissSeveralCards() {
        scanner.severalCards = nil
        board.status = loc("Scan canceled.")
    }

    func savePDF() async {
        guard canSave else { return }
        await export.savePDF()
    }

    func printPage() async {
        guard canSave else { return }
        await export.printPage()
    }

    /// Loads a picked image or PDF into `side` of the selected card.
    func importFile(_ url: URL, for side: CardSide) async {
        guard !scanner.isScanning else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let cardID = deck.selectedCard.id
            let image = try await scanner.processor.load(contentsOf: url)
            try await deck.accept(image, for: side, cardID: cardID)
        } catch {
            board.present(error)
        }
    }
}
