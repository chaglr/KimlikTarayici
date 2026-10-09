import Foundation
import KimlikCore

/// The documents on the page, the selected one, the guided scanning order and the file name.
@MainActor
@Observable
final class CardDeck {
    var cards: [CardEntry]
    var selectedCardID: CardEntry.ID?
    /// The card whose type is asked for ("Ne taradınız?") right after its first scan.
    var cardAwaitingTemplate: CardEntry.ID?

    private let board: StatusBoard
    private let settings: OutputSettings
    private let processor: ImageProcessor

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
        guard let step = nextStep else { return loc("Yeni Kart Ekle ve Tara") }
        return loc("Sıradakini Tara: \(step.card.name) – \(step.side.inlineTitle)")
    }

    /// What the user should do next, shown after every scan.
    var guidance: String {
        guard let step = nextStep else {
            return loc("Sayfa tamam: PDF kaydedin veya yazdırın. Başka kart için “Yeni Kart Ekle ve Tara”.")
        }
        return step.side == .back
            ? loc("Şimdi kartı çevirin ve “Sıradakini Tara”ya basın (\(step.card.name) – arka yüz).")
            : loc("Şimdi sıradaki kartı koyun: \(step.card.name) – ön yüz.")
    }

    /// e.g. `Personalausweis_Fuehrerschein`, from the cards that are on the page. A page holding batch cards
    /// without a type gets a general name instead (`Kimlikler_3_2026-10-09`).
    var fileBaseName: String {
        let onPage = cardsOnPage
        if onPage.contains(where: { $0.template == nil && $0.label != nil }) {
            return Self.generalFileName(count: onPage.count)
        }
        return ASCIIName.fileName(for: onPage.map(\.name))
    }

    static func generalFileName(count: Int, date: Date = .now) -> String {
        // A general word ("Kimlikler", "IDs", "Ausweise"…), kept ASCII like every other file name.
        ASCIIName.fileName(for: [loc("Kimlikler")]) + "_\(count)_"
            + date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    }

    /// Adds a card; without a template the user is asked what it is after the first scan.
    func addCard(_ template: DocumentTemplate? = nil) {
        cards.append(CardEntry(template: template))
        selectedCardID = cards.last?.id
        board.status = cards.count > OutputSettings.realSizeCardLimit
            ? [loc("Kart \(cards.count) eklendi."),
               loc("A4'e gerçek boyutta en fazla \(OutputSettings.realSizeCardLimit) kart sığar."),
               OutputSettings.overflowNote(settings.overflow)].joined(separator: " ")
            : loc("\(cards.last?.name ?? CardEntry.defaultName) eklendi. “Sıradakini Tara” ile ön yüzünü tarayın.")
    }

    func removeCard(_ cardID: CardEntry.ID) {
        guard cards.count > 1, let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards.remove(at: index)
        selectedCardID = cards.first?.id
    }

    func setTemplate(_ template: DocumentTemplate, for cardID: CardEntry.ID) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].template = template
        if cardAwaitingTemplate == cardID { cardAwaitingTemplate = nil }
        board.status = loc("\(template.name) olarak kaydedildi.") + " " + guidance
    }

    /// Adds batch cards to the list. Cards that were already scanned stay; empty placeholders are replaced.
    func append(_ entries: [CardEntry]) {
        guard !entries.isEmpty else { return }
        cards.removeAll { $0.images.isEmpty }
        cards += entries
        selectedCardID = entries.first?.id
    }

    /// Cuts the card out of a scan or file and stores it as `side` of the card `cardID`; reports the result.
    func accept(_ image: ScanImage, for side: CardSide, cardID: CardEntry.ID) async throws {
        // Front and back are the same card, so the side already scanned tells the size to expect.
        let otherSide: CardSide = side == .front ? .back : .front
        let expected = cards.first { $0.id == cardID }?.images[otherSide]?.cardSize
        let (sideImage, card) = try await processor.extractCard(from: image, expectedSize: expected)
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].images[side] = sideImage
        if cards[index].template == nil { cardAwaitingTemplate = cardID }
        let size = card.image.sizeInMillimeters
        let label = "\(cards[index].name) – \(side.inlineTitle)"
        guard card.foundEdges else {
            board.status = loc("\(label): kart sınırı bulunamadı. Görüntüde kartın çevresini fareyle sürükleyerek kırpın.")
            return
        }
        var parts = [loc("\(label) kırpıldı (\(size.millimetresText)).")]
        if abs(card.correctedAngle) >= 0.3 { parts.append(loc("\(abs(card.correctedAngle).degreesText()) eğiklik düzeltildi.")) }
        if card.quarterTurns != 0 {
            let turn = Double(card.quarterTurns * 90).degreesText(fractionLength: 0)
            parts.append(loc("Yazıya göre \(turn) çevrildi."))
        }
        if card.sizeMismatch, let expected {
            parts.append(loc("""
                Uyarı: diğer yüzle ölçü uyuşmuyor (beklenen \(expected.millimetresText)); \
                kırpmayı kontrol edin.
                """))
        }
        board.status = parts.joined(separator: " ")
    }

    func rotate(_ side: CardSide) async {
        await edit(side) { await $0.rotated($1) }
    }

    func reset(_ side: CardSide) async {
        guard await edit(side, { await $0.restored($1) }) else { return }
        board.status = loc("Orijinal tarama geri geldi. Kartın çevresini fareyle sürükleyerek seçebilirsiniz.")
    }

    func crop(_ side: CardSide, to pixelRect: CGRect) async {
        guard await edit(side, { await $0.cropped($1, to: pixelRect) }) else { return }
        board.status = loc("Elle kırpıldı. PDF kaydetmeden önce iki yüzü kontrol edin.")
    }

    /// Replaces a side of the selected card with an edited copy made off the main actor.
    @discardableResult
    private func edit(
        _ side: CardSide, _ change: @Sendable (ImageProcessor, SideImage) async -> SideImage?
    ) async -> Bool {
        let cardID = selectedCard.id
        guard let current = selectedCard.images[side], let edited = await change(processor, current),
              let index = cards.firstIndex(where: { $0.id == cardID }) else { return false }
        cards[index].images[side] = edited
        return true
    }
}
