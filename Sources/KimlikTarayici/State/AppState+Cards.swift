import Foundation
import KimlikCore

/// Documents on the page and the guided scanning order.
extension AppState {
    /// The next missing side in page order: each card's front, then its back, then the next card.
    var nextStep: (card: CardEntry, side: CardSide)? {
        for card in cards {
            if let side = card.sides.first(where: { card.images[$0] == nil }) { return (card, side) }
        }
        return nil
    }

    var nextStepTitle: String {
        guard let step = nextStep else { return loc("Yeni Kart Ekle ve Tara") }
        return loc("Sıradakini Tara: \(step.card.name) – \(step.side.inlineTitle)")
    }

    /// Guided flow: scans whatever is missing next, or starts a new card when the page is complete.
    func scanNext() async {
        if let step = nextStep {
            selectedCardID = step.card.id
            await scan(step.side)
        } else {
            addCard()
            await scan(.front)
        }
    }

    /// Adds a card; without a template the user is asked what it is after the first scan.
    func addCard(_ template: DocumentTemplate? = nil) {
        cards.append(CardEntry(template: template))
        selectedCardID = cards.last?.id
        status = cards.count > Self.realSizeCardLimit
            ? [loc("Kart \(cards.count) eklendi."), loc("A4'e gerçek boyutta en fazla \(Self.realSizeCardLimit) kart sığar."),
               loc("Fazlası küçültülerek yerleşir.")].joined(separator: " ")
            : loc("\(cards.last?.name ?? CardEntry.defaultName) eklendi. “Sıradakini Tara” ile ön yüzünü tarayın.")
    }

    func removeSelectedCard() {
        guard cards.count > 1 else { return }
        cards.remove(at: selectedIndex)
        selectedCardID = cards.first?.id
    }

    func setTemplate(_ template: DocumentTemplate, for cardID: CardEntry.ID) {
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].template = template
        if cardAwaitingTemplate == cardID { cardAwaitingTemplate = nil }
        status = loc("\(template.name) olarak kaydedildi.") + " " + guidance
    }

    /// e.g. `Personalausweis_Fuehrerschein`, from the cards that are on the page. A page holding batch cards
    /// without a type gets a general name instead (`Kimlikler_3_2026-10-09`).
    var fileBaseName: String {
        let onPage = cards.filter { !$0.pageImages.isEmpty }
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

    /// What the user should do next, shown after every scan.
    var guidance: String {
        guard let step = nextStep else {
            return loc("Sayfa tamam: PDF kaydedin veya yazdırın. Başka kart için “Yeni Kart Ekle ve Tara”.")
        }
        return step.side == .back
            ? loc("Şimdi kartı çevirin ve “Sıradakini Tara”ya basın (\(step.card.name) – arka yüz).")
            : loc("Şimdi sıradaki kartı koyun: \(step.card.name) – ön yüz.")
    }

    /// The preview's pages with the sides placed on each (thumbnails for the small page).
    var previewPages: [(layout: PageLayout, sides: [SideImage])] {
        guard let layout else { return [] }
        return [(layout, cards.flatMap(\.pageSides))]
    }

    /// The pages as they are saved and printed.
    var outputPages: [OutputPage] {
        guard let layout else { return [] }
        return [OutputPage(layout: layout, images: pageImages)]
    }
}
