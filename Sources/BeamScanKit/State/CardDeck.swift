import CoreGraphics
import Foundation
import BeamScanCore

/// The documents on the page, the selected one, the guided scanning order and the file name.
@MainActor
@Observable
final class CardDeck {
    var cards: [CardEntry]
    var selectedCardID: CardEntry.ID?
    /// The card whose type is asked for ("What did you scan?") right after its first scan.
    var cardAwaitingTemplate: CardEntry.ID?

    private let board: StatusBoard
    private let settings: OutputSettings
    private let processor: ImageProcessor
    /// The latest image edit; the next one waits for it, so quick edits build on each other.
    private var lastEdit: Task<Bool, Never>?
    private let recognition = RecognitionTasks()

    init(board: StatusBoard, settings: OutputSettings, processor: ImageProcessor = .shared) {
        self.board = board
        self.settings = settings
        self.processor = processor
        cards = [CardEntry()]
        selectedCardID = cards.first?.id
    }

    var selectedIndex: Int { cards.firstIndex { $0.id == selectedCardID } ?? 0 }
    var selectedCard: CardEntry { cards[selectedIndex] }

    func image(for side: CardSide) -> ScanImage? { selectedCard.images[side]?.current }

    /// Every loaded side in page order: card by card, front then back.
    var pageImages: [ScanImage] { cards.flatMap(\.pageImages) }
    /// Cards with at least one side on the page.
    var cardsOnPage: [CardEntry] { cards.filter { !$0.pageSides.isEmpty } }
    /// Cards that were scanned (empty placeholder cards are not counted).
    var scannedCardCount: Int { cards.filter { !$0.images.isEmpty }.count }

    /// The next missing side in page order: each card's front, then its back, then the next card.
    var nextStep: (card: CardEntry, side: CardSide)? {
        let scanned = cards.map { card in card.sides.map { card.images[$0] != nil } }
        guard let next = ScanOrder.nextMissing(scanned) else { return nil }
        let card = cards[next.card]
        return (card, card.sides[next.side])
    }

    var nextStepTitle: String {
        guard let step = nextStep else { return loc("Add and Scan New Card") }
        return loc("Scan Next: \(step.card.name) – \(step.side.inlineTitle)")
    }

    /// What the user should do next, shown after every scan.
    var guidance: String {
        guard let step = nextStep else {
            return loc("Page complete: save or print the PDF. For another card, use “Add and Scan New Card”.")
        }
        return step.side == .back
            ? loc("Now turn the card over and click “Scan Next” (\(step.card.name) – back).")
            : loc("Now place the next card: \(step.card.name) – front.")
    }

    /// e.g. `2026-10-27_Fuehrerschein`, from the cards that are on the page. A page holding batch cards
    /// without a type gets a general name instead (`Kimlikler_3_2026-10-09`).
    var fileBaseName: String {
        let onPage = cardsOnPage
        if IntelligenceSettings.shared.policy.suggestFileNames, onPage.contains(where: { $0.cardInfo != nil }) {
            // Joining every card's name on a page can exceed what a file system accepts: then a general name.
            let joined = onPage.map { $0.suggestedFileName ?? ASCIIName.fileName(for: [$0.name]) }.joined(separator: "_")
            return Self.limitedFileBaseName(onPage.count > 3 ? Self.generalFileName(count: onPage.count) : joined)
        }
        if onPage.contains(where: { $0.template == nil && $0.label != nil }) {
            return Self.limitedFileBaseName(Self.generalFileName(count: onPage.count))
        }
        return Self.limitedFileBaseName(ASCIIName.fileName(for: onPage.map(\.name)))
    }

    /// The types of `cards` (recognised, else the chosen template), each once, for the save sheet's type field.
    static func documentTypes(of cards: [CardEntry]) -> String {
        let suggest = IntelligenceSettings.shared.policy.suggestFileNames
        let types = cards.compactMap { (suggest ? $0.cardInfo?.documentType : nil) ?? $0.template?.name }
        return types.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.joined(separator: " ")
    }

    /// Longest file base name kept; file systems allow 255 bytes per name, and the date and extension follow.
    nonisolated static let maxFileBaseLength = 120

    nonisolated static func limitedFileBaseName(_ name: String) -> String {
        String(name.prefix(maxFileBaseLength))
    }

    static func generalFileName(count: Int, date: Date = .now) -> String {
        // A general word ("IDs", "IDs", "Ausweise"…), kept ASCII like every other file name.
        ASCIIName.fileName(for: [loc("IDs")]) + "_\(count)_"
            + date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    /// Adds a card; without a template the user is asked what it is after the first scan.
    func addCard(_ template: DocumentTemplate? = nil) {
        cards.append(CardEntry(template: template))
        selectedCardID = cards.last?.id
        board.status = loc("\(cards.last?.name ?? CardEntry.defaultName) added. Scan its front with “Scan Next”.")
    }

    func removeCard(_ cardID: CardEntry.ID) {
        guard cards.count > 1, let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        stopRecognition(of: [cardID])
        cards.remove(at: index)
        selectedCardID = cards.first?.id
    }

    /// Puts a removed card back at `index` (undo). Sides still without a recognition, because their
    /// recognition was cancelled when the card was removed, are recognized again.
    func restore(_ card: CardEntry, at index: Int) {
        cards.insert(card, at: min(index, cards.count))
        for side in card.images.keys where card.recognition[side] == nil { recognize(side, of: card.id) }
    }

    /// Every removal path goes through here: stops the card's recognition and drops its activity trace.
    private func stopRecognition(of cardIDs: [CardEntry.ID]) {
        for cardID in cardIDs {
            recognition.cancel(cardID)
            IntelligenceActivity.shared.forget(cardID)
        }
    }

    func setTemplate(_ template: DocumentTemplate, for cardID: CardEntry.ID) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].template = template
        if cardAwaitingTemplate == cardID { cardAwaitingTemplate = nil }
        board.status = loc("Set as \(template.name).") + " " + guidance
    }

    /// Stores a name the user typed for a card the model could not name; it becomes the suggested file name.
    func setName(_ name: String, for cardID: CardEntry.ID) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].recognition[.front, default: CardInfo()].documentType = clean
    }

    /// Adds batch cards to the list. Cards that were already scanned stay; empty placeholders are replaced.
    func append(_ entries: [CardEntry]) {
        guard !entries.isEmpty else { return }
        cards.removeAll { $0.images.isEmpty }
        cards += entries
        for entry in entries {
            for side in entry.images.keys where entry.recognition[side] == nil { recognize(side, of: entry.id) }
        }
        selectedCardID = entries.first?.id
    }

    /// Removes cards added earlier by `append`; the deck never stays empty.
    func remove(_ cardIDs: [CardEntry.ID]) {
        stopRecognition(of: cardIDs)
        cards.removeAll { cardIDs.contains($0.id) }
        if cards.isEmpty { cards = [CardEntry()] }
        selectedCardID = cards.first?.id
    }

    /// Cuts the card out of a scan or file and stores it as `side` of the card `cardID`; reports the result.
    /// `asksType` is false for files the user imported: they keep the default name and get no type question.
    /// `profile` is the scanner's; an imported file keeps the HP OfficeJet 5200's, the values the app was tuned with.
    func accept(
        _ image: ScanImage, for side: CardSide, cardID: CardEntry.ID, asksType: Bool = true,
        profile: ScannerProfile = .hpOfficeJet5200
    ) async throws {
        // Front and back are the same card, so the side already scanned tells the size to expect.
        let otherSide: CardSide = side == .front ? .back : .front
        let expected = cards.first { $0.id == cardID }?.images[otherSide]?.cardSize
        let (sideImage, card) = try await processor.extractCard(from: image, expectedSize: expected, profile: profile)
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].images[side] = sideImage
        if side == .front { cards[index].scanDate = .now }
        recognize(side, of: cardID)
        if asksType, cards[index].template == nil { cardAwaitingTemplate = cardID }
        let size = card.image.sizeInMillimeters
        let label = "\(cards[index].name) – \(side.inlineTitle)"
        guard card.foundEdges else {
            board.status = loc("\(label): card edge not found. Drag around the card in the image to crop it.")
            return
        }
        var parts = [loc("\(label) cropped (\(size.millimetresText)).")]
        if abs(card.correctedAngle) >= 0.3 { parts.append(loc("Corrected a \(abs(card.correctedAngle).degreesText()) tilt.")) }
        if card.quarterTurns != 0 {
            let turn = Double(card.quarterTurns * 90).degreesText(fractionLength: 0)
            parts.append(loc("Rotated \(turn) to match the text."))
        }
        if card.sizeMismatch, let expected {
            parts.append(loc("""
                Warning: the size does not match the other side (expected \(expected.millimetresText)); \
                check the crop.
                """))
        }
        board.status = parts.joined(separator: " ")
    }

    /// Starts recognition again for every scanned side without a result, e.g. after a settings change cancelled it.
    func restartMissingRecognition() {
        guard IntelligenceSettings.shared.policy.recognizeDocuments else { return }
        for card in cards {
            for side in card.sides where card.images[side] != nil && card.recognition[side] == nil {
                recognize(side, of: card.id)
            }
        }
    }

    private func recognize(_ side: CardSide, of cardID: CardEntry.ID) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }),
              let image = cards[index].images[side]?.current else { return }
        cards[index].recognition[side] = nil
        recognition.start(cardID, side: side, image: image, processor: processor) { [weak self] info in
            guard let self, let index = cards.firstIndex(where: { $0.id == cardID }),
                  cards[index].images[side]?.current.cgImage === image.cgImage else { return }
            cards[index].recognition[side] = IntelligenceSettings.shared.named(info)
            IntelligenceSettings.shared.report(info, board: board)
        }
    }

    func rotate(_ side: CardSide) async {
        await edit(side) { await $0.rotated($1) }
    }

    func reset(_ side: CardSide) async {
        guard await edit(side, { await $0.restored($1) }) else { return }
        board.status = loc("Original scan restored. Drag around the card with the mouse to select it.")
    }

    func crop(_ side: CardSide, to pixelRect: CGRect) async {
        // The rectangle was drawn on the image shown now; it means nothing on an image edited meanwhile.
        let shown = image(for: side)?.cgImage
        guard await edit(side, expecting: shown, { await $0.cropped($1, to: pixelRect) }) else { return }
        board.status = loc("Cropped by hand. Check both sides before saving the PDF.")
    }

    /// Crops `side` along four corners placed on its uncropped scan.
    func crop(_ side: CardSide, corners: [CGPoint]) async {
        // The corners were placed on the scan shown now; a redaction meanwhile replaced it.
        let shown = image(for: side)?.cgImage
        guard await edit(side, expecting: shown, { await $0.cropped($1, corners: corners) }) else { return }
        board.status = loc("Cropped by hand. Check both sides before saving the PDF.")
    }

    func redact(_ side: CardSide, _ pixelRects: [CGRect]) async {
        // Like a crop, the boxes were drawn on the image shown now.
        let shown = image(for: side)?.cgImage
        guard await edit(side, expecting: shown, { await $0.redacted($1, pixelRects) }) else { return }
        board.status = loc("Redacted. The covered area is black in the PDF and left out of its text.")
    }

    /// Replaces a side of the selected card with an edited copy made off the main actor. Edits run one after
    /// another, each on the result of the one before. `expecting`: the edit is skipped unless the side still
    /// shows this image when its turn comes.
    @discardableResult
    private func edit(
        _ side: CardSide, expecting expected: CGImage? = nil,
        _ change: @escaping @Sendable (ImageProcessor, SideImage) async -> SideImage?
    ) async -> Bool {
        let cardID = selectedCard.id
        let previous = lastEdit
        let task = Task { [weak self] in
            _ = await previous?.value
            return await self?.apply(change, to: side, of: cardID, expecting: expected) ?? false
        }
        lastEdit = task
        return await task.value
    }

    private func apply(
        _ change: @Sendable (ImageProcessor, SideImage) async -> SideImage?, to side: CardSide,
        of cardID: CardEntry.ID, expecting expected: CGImage?
    ) async -> Bool {
        guard let start = cards.first(where: { $0.id == cardID })?.images[side],
              expected.map({ $0 === start.current.cgImage }) ?? true,
              let edited = await change(processor, start),
              let index = cards.firstIndex(where: { $0.id == cardID }),
              // A new scan may have replaced the side while the edit was made.
              cards[index].images[side]?.current.cgImage === start.current.cgImage
        else { return false }
        cards[index].images[side] = edited
        recognize(side, of: cardID)
        return true
    }
}
