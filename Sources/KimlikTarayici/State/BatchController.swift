import Foundation
import KimlikCore

/// Batch scan: every card on the glass in one pass, fronts first, then the backs in the same order; then
/// saved on one page or as one PDF per card.
@MainActor
@Observable
final class BatchController {
    var session = BatchSession()

    private let scanner: ScanController
    private let connection: ScannerConnection
    private let settings: OutputSettings
    private let deck: CardDeck
    private let board: StatusBoard
    private let export: ExportService

    init(
        scanner: ScanController, connection: ScannerConnection, settings: OutputSettings, deck: CardDeck,
        board: StatusBoard, export: ExportService
    ) {
        self.scanner = scanner
        self.connection = connection
        self.settings = settings
        self.deck = deck
        self.board = board
        self.export = export
    }

    var stepTitle: String {
        switch session.phase {
        case .fronts: loc("Scan Fronts")
        case .backs where session.backCountMismatch != nil: loc("Rescan Backs")
        case .backs: loc("Scan Backs")
        case .choosing: loc("How to Save?")
        case .naming: loc("Name Cards")
        case .done: loc("New Batch Scan")
        }
    }

    var canRunStep: Bool {
        switch session.phase {
        case .fronts, .backs: scanner.canStart
        case .choosing, .naming, .done: !scanner.isScanning
        }
    }

    /// The primary action of the current step (⌘T in Batch mode).
    func runStep() async {
        switch session.phase {
        case .fronts: await scanPass(.front)
        case .backs: await scanPass(.back)
        case .choosing, .naming: session.showsChoice = true
        case .done: restart()
        }
    }

    func restart() {
        guard !scanner.isScanning else { return }
        session = BatchSession()
        board.warning = nil
        board.status = BatchPhase.fronts.instruction + " " + loc("Then click “Scan Fronts”.")
    }

    /// Starts a new batch with the fronts pass, e.g. after a single-card scan found several cards.
    /// `preview` is a whole-glass preview taken moments ago; the cards are located on it without a new one.
    func scanFronts(reusing preview: ScanImage?) async {
        guard scanner.canStart else { return }
        restart()
        await scanPass(.front, preview: preview)
    }

    /// The "One PDF" choice for this batch: the cards already in the list plus these, over as many pages as
    /// `settings.overflow` allows.
    var onePDFPlan: PagePlan { export.plan(for: onePDFEntries) }

    /// The cards a "One PDF" save would hold: the ones already in the list plus this batch.
    var onePDFEntries: [CardEntry] {
        deck.cardsOnPage + session.items.enumerated().map { $1.cardEntry(number: $0 + 1) }
    }

    /// A batch card as the left rail shows it; the backs are still to come during the fronts and backs passes.
    func railEntry(_ item: BatchItem, number: Int) -> CardEntry {
        var entry = item.cardEntry(number: number)
        entry.backless = item.back == nil && session.phase != .fronts && session.phase != .backs
        return entry
    }

    /// "No back": the cards have no back worth scanning (passport data pages, for example).
    func skipBacks() {
        guard session.phase == .backs, !scanner.isScanning else { return }
        for index in session.items.indices { session.items[index].back = nil }
        session.backCountMismatch = nil
        board.warning = nil
        board.status = loc("Backs skipped; the cards will be saved with their fronts only.")
        askForLayout()
    }

    /// Keeps the backs paired by order although their number did not match the fronts.
    func acceptMismatchedBacks() {
        guard session.phase == .backs, session.backCountMismatch != nil else { return }
        session.backCountMismatch = nil
        board.warning = nil
        askForLayout()
    }

    // MARK: - Saving

    func chooseOnePage() {
        guard !session.items.isEmpty else { return }
        session.layout = .onePage
        // The save panel is for the sheet's choice; the inline choice leaves it to the Save button.
        session.afterSheet = session.showsChoice ? .savePDF : nil
        session.showsChoice = false
        commitCards()
        session.phase = .done
        let placed = settings.overflow == .newPage
            ? loc("\(session.items.count) cards placed in one PDF.")
            : loc("\(session.items.count) cards placed on one A4 page.")
        board.status = ([placed] + [export.overflowNote].compactMap(\.self)).joined(separator: " ")
        // The save panel opens once the sheet has closed, see `sheetDismissed`.
    }

    func chooseSeparatePages() {
        guard !session.items.isEmpty else { return }
        session.layout = .separatePages
        session.namingIndex = 0
        session.phase = .naming
    }

    /// Names the card being asked about and moves to the next; after the last one the PDFs are written.
    func nameCard(_ template: DocumentTemplate) {
        guard session.phase == .naming, session.items.indices.contains(session.namingIndex) else { return }
        session.items[session.namingIndex].template = template
        if session.namingIndex + 1 < session.items.count {
            session.namingIndex += 1
            return
        }
        session.showsChoice = false
        commitCards()
        session.phase = .done
        session.afterSheet = .chooseFolder
    }

    /// Takes the saved cards out of the list again and asks once more how to save them. Edits made to them
    /// in the list (rotate, crop, rescan) are kept.
    func changeLayout() {
        guard session.phase == .done, !scanner.isScanning else { return }
        takeBackEdits()
        deck.remove(session.committedCardIDs)
        session.committedCardIDs = []
        session.layout = nil
        session.savedFolder = nil
        board.warning = nil
        board.status = BatchPhase.choosing.instruction
        askForLayout()
    }

    func previousCard() {
        if session.namingIndex > 0 {
            session.namingIndex -= 1
        } else {
            session.layout = nil
            session.phase = .choosing
        }
    }

    /// Runs what the sheet left to do once it has closed (a panel cannot open over a closing sheet).
    func sheetDismissed() async {
        let next = session.afterSheet
        session.afterSheet = nil
        switch next {
        case .savePDF: await export.savePDF()
        case .chooseFolder: export.requestFolderExport()
        case nil: break
        }
    }

    /// Writes one PDF per batch card into `folder`, as the cards are in the list now (with any edits made
    /// there since); returns the files.
    func exportSeparatePages(to folder: URL) async -> [URL] {
        let entries = deck.cards.filter { session.committedCardIDs.contains($0.id) }
        let files = await export.exportSeparatePages(entries, to: folder)
        if !files.isEmpty { session.savedFolder = folder }
        return files
    }

    // MARK: - Private

    private func askForLayout() {
        session.phase = .choosing
        session.showsChoice = true
    }

    /// Copies the committed cards' current images and types from the list back into the batch items.
    private func takeBackEdits() {
        for (index, cardID) in session.committedCardIDs.enumerated() where session.items.indices.contains(index) {
            guard let card = deck.cards.first(where: { $0.id == cardID }) else { continue }
            if let front = card.images[.front] { session.items[index].front = front }
            session.items[index].back = card.images[.back] ?? session.items[index].back
            session.items[index].template = card.template
        }
    }

    private func commitCards() {
        let entries = session.items.enumerated().map { $1.cardEntry(number: $0 + 1) }
        session.committedCardIDs = entries.map(\.id)
        deck.append(entries)
    }

    private func scanPass(_ side: CardSide, preview: ScanImage? = nil) async {
        let dpi = scanner.effectiveDPI
        let pass = side == .front ? loc("Fronts") : loc("Backs")
        let message = side == .front
            ? loc("Scanning fronts (\(dpi) dpi)… Do not open the lid.")
            : loc("Scanning backs (\(dpi) dpi)… Do not open the lid.")
        await scanner.run(side, status: message) {
            try await self.performScan(side, pass: pass, preview: preview)
        }
    }

    private func performScan(_ side: CardSide, pass: String, preview recent: ScanImage?) async throws {
        let dpi = scanner.effectiveDPI
        let processor = scanner.processor
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        scanner.enter(.preview)
        board.status = loc("\(pass): scanning a quick preview…")
        let preview = try await scanner.previewImage(client, caps: caps, recent: recent)
        scanner.enter(.locating)
        let analysis = try await processor.analyse(preview)
        let rects = analysis.cardRects
        // Several objects on the glass are the point here; only the open lid is worth a warning.
        let glassNotes = analysis.warnings.filter { $0 != .severalObjects }.map(\.message)
        guard let first = rects.first, let region = MultiCard.scanRegion(for: rects, previewDPI: preview.dpi) else {
            board.status = loc("\(pass): no card found on the glass.")
            let hint = loc("""
                No card found on the glass. Place the cards 3–5 mm in from the edges with at least 1 cm between them, \
                close the lid and scan again.
                """)
            board.warning = ([hint] + glassNotes).joined(separator: "\n")
            return
        }
        board.status = loc("\(rects.count) cards found.") + " " + loc("Scanning only the cards' area at \(dpi) dpi…")
        scanner.expectScan(of: rects.dropFirst().reduce(first) { $0.union($1) }, in: preview)
        scanner.enter(.scanning)
        let data = try await client.scanPlaten(
            dpi: dpi, color: try ScanController.color(settings.color, supportedBy: caps), capabilities: caps,
            region: region, onBusy: scanner.busyReporter
        )
        scanner.enter(.processing)
        // A back has the size of the front at the same position.
        let expected = side == .back ? session.items.map(\.front.cardSize) : []
        let scan = try await processor.load(data, dpi: Double(dpi))
        let cut = try await processor.extractCards(
            from: scan, rects: rects, previewDPI: preview.dpi, region: region, expected: expected
        )
        var notes = glassNotes + Self.edgeNotes(rects, in: preview)
        for (index, card) in cut.map(\.card).enumerated() {
            if !card.foundEdges {
                notes.append(loc("Card \(index + 1): edge not found; in Single mode you can select the card and crop it by hand."))
            } else if card.sizeMismatch, side == .back {
                notes.append(loc("Card \(index + 1): the back is not the same size as the front; the order may be mixed up."))
            }
        }
        let sides = cut.map(\.side)
        if side == .front { storeFronts(sides) } else { notes += storeBacks(sides) }
        board.warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

    private func storeFronts(_ sides: [SideImage]) {
        session.items = sides.map { BatchItem(front: $0) }
        session.backCountMismatch = nil
        session.phase = .backs
        board.status = loc("\(sides.count) cards found.") + " "
            + loc("Now turn the cards over in the same place and order and click “Scan Backs”. If they have no backs, click “No back”.")
    }

    /// Pairs backs with fronts by order; returns a warning when the counts differ.
    private func storeBacks(_ sides: [SideImage]) -> [String] {
        let fronts = session.items.count
        let pairing = BatchPairing.pair(fronts: fronts, backs: sides)
        for (index, back) in pairing.backs.enumerated() { session.items[index].back = back }
        guard pairing.mismatch != nil else {
            session.backCountMismatch = nil
            board.status = loc("Backs matched for \(fronts) cards.")
            askForLayout()
            return []
        }
        session.backCountMismatch = sides.count
        let paired = pairing.pairedCount
        board.status = loc("The number of backs does not match the fronts.")
        return [[
            loc("Cards found – fronts: \(fronts), backs: \(sides.count)."),
            loc("The first \(paired) cards were paired by order."),
            sides.count < fronts ? loc("The remaining cards have no back.") : loc("The extra backs were not used."),
            loc("Turn the cards over in the same place and order and scan the backs again, or click “Continue Anyway”.")
        ].joined(separator: " ")]
    }

    private static func edgeNotes(_ rects: [CGRect], in preview: ScanImage) -> [String] {
        rects.enumerated().compactMap { index, rect in
            let edges = AutoCrop.touchedEdges(rect, of: preview).map(\.title)
            guard !edges.isEmpty else { return nil }
            return loc("Card \(index + 1) touches the edge of the glass (\(edges.formatted(.list(type: .and)))).") + " "
                + ScanController.edgeAdvice
        }
    }
}
