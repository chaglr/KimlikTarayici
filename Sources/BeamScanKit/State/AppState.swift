import Foundation
import BeamScanCore

/// Composes the app's models and holds what spans them (the scan mode, the guided next scan).
@MainActor
@Observable
final class AppState {
    var isImporting = false
    var isPreparingShare = false
    /// The running import, so Cancel can stop it (see `startImport`).
    var importTask: Task<Void, Never>?
    var shareURLs: [URL] = []
    /// The folder of the latest share; a sharing service may still read it, so Clear All keeps it.
    var lastShareFolder: URL?
    /// Asks the window to confirm "Clear All" (the view shows the dialog).
    var confirmsClearAll = false
    let intelligence = IntelligenceSettings.shared
    let board = StatusBoard()
    let settings = OutputSettings()
    let connection = ScannerConnection()
    let templates = TemplateStore()
    let deck: CardDeck
    let scanner: ScanController
    let export: ExportService
    let documents: DocumentsController
    let batch: BatchController
    let photos: PhotosController
    private let readyNotifier: ScannerReadyNotifier

    /// Single: one card at a time (guided). Batch: several cards per pass, see `BatchController`.
    /// Photos: photographs at the highest resolution, see `PhotosController`.
    /// True when the last mode change moved to a later segment (the content slides in from the right).
    var modeMovesForward = true
    /// The warning (and ID cards' expiry dates) each type left when another was chosen, by its place in the type switch.
    /// Memory only; Clear All empties it.
    var tabWarnings: [Int: (warning: String?, expired: Set<Date>)] = [:]
    var scanMode = ScanMode.single {
        didSet {
            // Set before the view is rebuilt, so the slide follows the segments: later means from the right.
            modeMovesForward = scanMode.pickerPosition >= oldValue.pickerPosition
            // Each type keeps its own warning: the Photos tab's edge notes showed under the empty ID Cards pane.
            if scanMode.pickerPosition != oldValue.pickerPosition {
                tabWarnings[oldValue.pickerPosition] = (board.warning, board.expiredDocuments)
                let restored = tabWarnings.removeValue(forKey: scanMode.pickerPosition)
                board.warning = restored?.warning
                board.expiredDocuments = restored?.expired ?? []
            }
            settings.use(scanMode)
            settings.adopt(resolutions: connection.resolutions)
            guard !scanner.isScanning else { return }
            if scanMode == .multi, batch.session.phase == .fronts {
                board.status = loc("Place the cards and click “Scan Fronts”.")
            } else if scanMode == .photos, photos.photos.isEmpty {
                board.status = PhotosController.instruction + " " + loc("Then click “Scan Photos”.")
            } else if scanMode == .documents {
                // Without this the Photos hint stayed under the pages.
                board.status = loc("Load the paper face up in the feeder, or scan a single page on the glass.")
            } else if scanMode == .single {
                // Without this the Photos or Batch hint stayed under the cards after the user came back.
                board.status = deck.pageImages.isEmpty ? StatusBoard.singleHint : deck.guidance
            }
        }
    }

    init() {
        deck = CardDeck(board: board, settings: settings)
        scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
        export = ExportService(deck: deck, settings: settings, board: board)
        batch = BatchController(
            scanner: scanner, connection: connection, settings: settings, deck: deck, board: board, export: export
        )
        documents = DocumentsController(scanner: scanner, connection: connection, settings: settings, board: board)
        photos = PhotosController(scanner: scanner, connection: connection, settings: settings, board: board, export: export)
        readyNotifier = ScannerReadyNotifier(board: board)
        // A settings change cancels running recognitions; the scanned cards without a result are recognised again.
        intelligence.onRecognitionCancelled = { [weak self] in self?.deck.restartMissingRecognition() }
        connection.printer.onUnreachable = { [readyNotifier] in readyNotifier.prepare() }
        connection.printer.onBackOnline = { [weak self] in
            guard let self, !scanner.isScanning else { return }
            readyNotifier.scannerIsBack(name: connection.scannerName)
        }
    }

    /// Whether the A4 PDF of the list can be saved or printed. A batch is saved from its own panel: as one PDF,
    /// or per card to a folder, so the A4 actions wait for the "One PDF" choice.
    var canSave: Bool {
        guard !isImporting else { return false }
        if scanMode == .documents { return documents.canSave }
        guard !deck.pageImages.isEmpty, !scanner.isScanning, batch.redactionsInFlight == 0 else { return false }
        return showsPageActions
    }

    /// Whether the output panel offers "Save A4 PDF…" and "Print": not for a batch saved as separate files, nor
    /// in Photos mode (image files) or Documents mode (its own PDF).
    var showsPageActions: Bool {
        switch scanMode {
        case .single: true
        case .multi: batch.session.layout == .onePage
        case .photos, .documents: false
        }
    }

    /// The cards the output panel previews: the list, or in Batch mode before the choice what "One PDF" would hold.
    var outputCards: [CardEntry] {
        scanMode == .multi && batch.session.layout == nil ? batch.onePDFEntries : deck.cardsOnPage
    }

    /// The A4 pages of `outputCards`; none for separate files, which have no shared page.
    var outputPreviewPages: [(layout: PageLayout, sides: [SideImage])] {
        scanMode == .multi && batch.session.layout == .separatePages ? [] : export.previewPages(for: outputCards)
    }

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
        board.report(loc("Scan canceled."))
    }

    func savePDF(fileName: String? = nil) async {
        guard canSave else { return }
        if scanMode == .documents { await documents.savePDF() } else { await export.savePDF(fileName: fileName) }
    }

    func printPage() async {
        guard canSave, scanMode != .documents else { return }
        await export.printPage()
    }

}
