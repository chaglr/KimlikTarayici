import Foundation
import KimlikCore

/// Batch scan: every card on the glass in one pass, fronts first, then the backs in the same order; then
/// saved on one page or as one PDF per card.
@MainActor
@Observable
final class BatchController {
    var session = BatchSession()

    let scanner: ScanController
    private let connection: ScannerConnection
    let settings: OutputSettings
    let deck: CardDeck
    let board: StatusBoard
    private let export: ExportService
    let recognition = RecognitionTasks()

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
        recognition.cancelAll()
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
        for index in session.items.indices {
            recognition.cancel(session.items[index].id, side: .back)
            session.items[index].back = nil
            session.items[index].recognition[.back] = nil
        }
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
        let placed = loc("\(session.items.count) cards placed in one PDF.")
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
        for index in session.items.indices {
            for side in CardSide.allCases where session.items[index].recognition[side] == nil {
                recognize(side, at: index)
            }
        }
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

    /// Clean up a batch into one PDF by default. The layout sheet opens only when the user asks ("How to Save?").
    private func applyDefaultLayout() {
        session.phase = .choosing
        chooseOnePage()
    }

    private func askForLayout() {
        session.phase = .choosing
        session.showsChoice = true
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

    /// One pass over the glass; also run by `scanFrontsOnly` (see CardScanJob.swift).
    func performScan(_ side: CardSide, pass: String, preview recent: ScanImage?) async throws {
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
        guard !stopsAtEdges(rects, in: preview, notes: glassNotes) else { return }
        board.status = loc("\(rects.count) cards found.") + " " + loc("Scanning only the cards' area at \(dpi) dpi…")
        scanner.expectScan(of: rects.dropFirst().reduce(first) { $0.union($1) }, in: preview, showing: rects)
        scanner.enter(.scanning)
        let data = try await client.scanPlaten(
            dpi: dpi, color: try ScanController.color(settings.color, supportedBy: caps), capabilities: caps,
            region: region, intent: settings.scanIntent,
            brightness: settings.brightness, contrast: settings.contrast, onBusy: scanner.busyReporter
        )
        scanner.enter(.processing)
        // A back has the size of the front at the same position.
        let expected = side == .back ? session.items.map(\.front.cardSize) : []
        RawScanLog.save(pass: pass, preview: preview, rects: rects, scan: data)
        let scan = try await processor.load(data, dpi: Double(dpi))
        let cut = try await processor.extractCards(
            from: scan, rects: rects, previewDPI: preview.dpi, region: region, expected: expected
        )
        var notes = glassNotes + Self.edgeNotes(rects, in: preview, cards: cut.map(\.card))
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
        recognition.cancelAll()
        session.items = sides.map { BatchItem(front: $0) }
        for index in session.items.indices { recognize(.front, at: index) }
        session.backCountMismatch = nil
        session.phase = .backs
        board.status = loc("\(sides.count) cards found.") + " "
            + loc("Now turn the cards over in the same place and order and click “Scan Backs”. If they have no backs, click “No back”.")
    }

    /// Pairs backs with fronts by order; returns a warning when the counts differ.
    private func storeBacks(_ sides: [SideImage]) -> [String] {
        let fronts = session.items.count
        let pairing = BatchPairing.pair(fronts: fronts, backs: sides)
        for (index, back) in pairing.backs.enumerated() {
            recognition.cancel(session.items[index].id, side: .back)
            session.items[index].back = back
            session.items[index].recognition[.back] = nil
            if back != nil { recognize(.back, at: index) }
        }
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
}

// MARK: - Starting over

extension BatchController {
    /// "New Batch Scan": the cards of the last batch leave the page too. Undo brings back both.
    func startOver(undoManager: UndoManager?) {
        guard !scanner.isScanning else { return }
        let before = snapshot
        deck.remove(deck.cards.map(\.id))
        restart()
        registerUndo(to: before, named: loc("New Batch Scan"), undoManager: undoManager)
    }

    struct Snapshot {
        let session: BatchSession
        let cards: [CardEntry]
        let selection: CardEntry.ID?
    }

    var snapshot: Snapshot { Snapshot(session: session, cards: deck.cards, selection: deck.selectedCardID) }

    /// The cards and images a whole-batch undo would overwrite.
    var undoState: BatchUndoState {
        func identity(_ side: SideImage?) -> ObjectIdentifier? { side.map { ObjectIdentifier($0.current.cgImage) } }
        return BatchUndoState(
            phase: session.phase, committed: session.committedCardIDs,
            items: session.items.map(\.id), cards: deck.cards.map(\.id),
            images: session.items.flatMap { [identity($0.front), identity($0.back)] }
                + deck.cards.flatMap { [identity($0.images[.front]), identity($0.images[.back])] }
        )
    }

    /// Undo puts `before` back, but only while nothing else changed the batch or its cards: a scan, rotation or
    /// other edit since would otherwise be thrown away without a word.
    func registerUndo(to before: Snapshot, named name: String, undoManager: UndoManager?) {
        let after = undoState
        // Each entry keeps a snapshot of the whole batch; a bounded history keeps memory in check.
        undoManager?.levelsOfUndo = 20
        undoManager?.registerUndo(withTarget: self) { target in
            guard !target.scanner.isScanning, target.undoState == after else {
                target.board.status = loc("This change can no longer be undone.")
                return
            }
            target.restore(session: before.session, cards: before.cards, selection: before.selection)
        }
        undoManager?.setActionName(name)
    }

    /// Puts back a batch and its cards from a snapshot; recognition cut short starts again.
    func restore(session: BatchSession, cards: [CardEntry], selection: CardEntry.ID?) {
        guard !scanner.isScanning else { return }
        recognition.cancelAll()
        self.session = session
        deck.cards = cards
        deck.selectedCardID = selection
        board.warning = nil
        deck.restartMissingRecognition()
        // Committed items are recognised through their deck cards.
        guard session.committedCardIDs.isEmpty, IntelligenceSettings.shared.policy.recognizeDocuments else { return }
        for index in session.items.indices {
            for side in [CardSide.front, .back] where session.items[index].recognition[side] == nil {
                recognize(side, at: index)
            }
        }
    }
}

/// See `BatchController.undoState`; images are compared by identity, so an edited side counts as a change.
struct BatchUndoState: Equatable {
    let phase: BatchPhase
    let committed: [UUID]
    let items: [UUID]
    let cards: [UUID]
    let images: [ObjectIdentifier?]
}
