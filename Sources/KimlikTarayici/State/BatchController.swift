import Foundation
import KimlikCore

/// Çoklu tarama: every card on the glass in one pass, fronts first, then the backs in the same order; then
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
        case .fronts: loc("Ön Yüzleri Tara")
        case .backs where session.backCountMismatch != nil: loc("Arka Yüzleri Yeniden Tara")
        case .backs: loc("Arka Yüzleri Tara")
        case .choosing: loc("Nasıl Kaydedilsin?")
        case .naming: loc("Kartları Adlandır")
        case .done: loc("Yeni Çoklu Tarama")
        }
    }

    var canRunStep: Bool {
        switch session.phase {
        case .fronts, .backs: scanner.canStart
        case .choosing, .naming, .done: !scanner.isScanning
        }
    }

    /// The primary action of the current step (⌘T in Çoklu mode).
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
        board.status = BatchPhase.fronts.instruction + " " + loc("Sonra “Ön Yüzleri Tara”ya basın.")
    }

    /// "Arka yüz yok": the cards have no back worth scanning (passport data pages, for example).
    func skipBacks() {
        guard session.phase == .backs, !scanner.isScanning else { return }
        for index in session.items.indices { session.items[index].back = nil }
        session.backCountMismatch = nil
        board.warning = nil
        board.status = loc("Arka yüzler atlandı; kartlar yalnız ön yüzle kaydedilecek.")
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

    /// Cards on the page after the batch is added: those already scanned plus the batch.
    var cardsOnPageWithBatch: Int { deck.scannedCardCount + session.items.count }

    func chooseOnePage() {
        guard !session.items.isEmpty else { return }
        session.layout = .onePage
        session.showsChoice = false
        commitCards()
        session.phase = .done
        let count = deck.cardsOnPage.count
        board.status = loc("\(session.items.count) kart tek A4 sayfaya yerleştirildi.")
            + (count > OutputSettings.realSizeCardLimit ? " " + loc("Kartlar A4'e sığmak için küçültüldü.") : "")
        // The save panel opens once the sheet has closed, see `sheetDismissed`.
        session.afterSheet = .savePDF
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

    /// Writes one PDF per batch card into `folder`; returns the files.
    func exportSeparatePages(to folder: URL) async -> [URL] {
        let entries = session.items.enumerated().map { $1.cardEntry(number: $0 + 1) }
        let files = await export.exportSeparatePages(entries, to: folder)
        if !files.isEmpty { session.savedFolder = folder }
        return files
    }

    // MARK: - Private

    private func askForLayout() {
        session.phase = .choosing
        session.showsChoice = true
    }

    private func commitCards() {
        deck.append(session.items.enumerated().map { $1.cardEntry(number: $0 + 1) })
    }

    private func scanPass(_ side: CardSide) async {
        let dpi = settings.dpi
        let pass = side == .front ? loc("Ön yüzler") : loc("Arka yüzler")
        let message = side == .front
            ? loc("Ön yüzler taranıyor (\(dpi) dpi)… Kapağı açmayın.")
            : loc("Arka yüzler taranıyor (\(dpi) dpi)… Kapağı açmayın.")
        await scanner.run(side, status: message) {
            try await self.performScan(side, pass: pass)
        }
    }

    private func performScan(_ side: CardSide, pass: String) async throws {
        let dpi = settings.dpi
        let processor = scanner.processor
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        scanner.enter(.preview)
        board.status = loc("\(pass): hızlı ön izleme taranıyor…")
        let preview = try await scanner.previewImage(client, caps: caps)
        scanner.enter(.locating)
        let analysis = try await processor.analyse(preview)
        let rects = analysis.cardRects
        // Several objects on the glass are the point here; only the open lid is worth a warning.
        let glassNotes = analysis.warnings.filter { $0 != .severalObjects }.map(\.message)
        guard let first = rects.first, let region = MultiCard.scanRegion(for: rects, previewDPI: preview.dpi) else {
            board.status = loc("\(pass): camda kart bulunamadı.")
            let hint = loc("""
                Camda kart bulunamadı. Kartları kenarlardan 3–5 mm içeride, aralarında en az 1 cm boşlukla \
                yerleştirin, kapağı kapatıp yeniden tarayın.
                """)
            board.warning = ([hint] + glassNotes).joined(separator: "\n")
            return
        }
        board.status = loc("\(rects.count) kart bulundu.") + " " + loc("Yalnızca kartların bölgesi \(dpi) dpi taranıyor…")
        scanner.expectScan(of: rects.dropFirst().reduce(first) { $0.union($1) }, in: preview)
        scanner.enter(.scanning)
        let data = try await client.scanPlaten(dpi: dpi, color: settings.color, capabilities: caps, region: region)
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
                notes.append(loc("Kart \(index + 1): sınırı bulunamadı; Tekli modda kartı seçip elle kırpabilirsiniz."))
            } else if card.sizeMismatch, side == .back {
                notes.append(loc("Kart \(index + 1): arka yüz ön yüzle aynı ölçüde değil, sıra karışmış olabilir."))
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
        board.status = loc("\(sides.count) kart bulundu.") + " "
            + loc("Şimdi kartları aynı yerde, aynı sırayla çevirin ve “Arka Yüzleri Tara”ya basın. Arka yüzleri yoksa “Arka yüz yok”.")
    }

    /// Pairs backs with fronts by order; returns a warning when the counts differ.
    private func storeBacks(_ sides: [SideImage]) -> [String] {
        let fronts = session.items.count
        for index in session.items.indices { session.items[index].back = index < sides.count ? sides[index] : nil }
        guard sides.count != fronts else {
            session.backCountMismatch = nil
            board.status = loc("\(fronts) kartın arka yüzü eşleşti.")
            askForLayout()
            return []
        }
        session.backCountMismatch = sides.count
        let paired = min(sides.count, fronts)
        board.status = loc("Arka yüz sayısı ön yüzlerle uyuşmuyor.")
        return [[
            loc("Kart sayısı: ön yüzler \(fronts), arka yüzler \(sides.count)."),
            loc("Sıraya göre ilk \(paired) kart eşleştirildi."),
            sides.count < fronts ? loc("Kalanların arka yüzü boş kaldı.") : loc("Fazla arka yüzler kullanılmadı."),
            loc("Kartları aynı yerde, aynı sırayla çevirip arka yüzleri yeniden tarayın ya da “Yine de devam et”e basın.")
        ].joined(separator: " ")]
    }

    private static func edgeNotes(_ rects: [CGRect], in preview: ScanImage) -> [String] {
        rects.enumerated().compactMap { index, rect in
            let edges = AutoCrop.touchedEdges(rect, of: preview).map(\.title)
            guard !edges.isEmpty else { return nil }
            return loc("Kart \(index + 1) camın kenarına dayalı (\(edges.joined(separator: ", "))).") + " "
                + ScanController.edgeAdvice
        }
    }
}
