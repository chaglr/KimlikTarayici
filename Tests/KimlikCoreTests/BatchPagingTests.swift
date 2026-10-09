import CoreGraphics
import Foundation
@testable import KimlikCore
import Testing

/// A full glass of ID cards (two columns of four) saved as "One PDF": how the cards spread over A4 pages
/// and whether every back stays with its front.
struct BatchPagingTests {
    /// The most ID-1 cards the A4 glass holds with room between them.
    private let glassCapacity = 8
    private let twoSided = [CardGeometry.id1, CardGeometry.id1]

    /// `"<card>-<side>"` labels for `cards`, to follow each side through `PagePlan.split`.
    private func labels(_ cards: [[CGSize]]) -> [[String]] {
        cards.indices.map { card in cards[card].indices.map { "\(card)-\($0)" } }
    }

    /// Every page holds whole cards (front and back together), in order, and one frame per side.
    private func expectCardsStayWhole(
        _ plan: PagePlan, _ cards: [[CGSize]], sourceLocation: SourceLocation = #_sourceLocation
    ) {
        let labels = labels(cards)
        let pages = plan.split(labels)
        #expect(pages.flatMap(\.self) == labels.flatMap(\.self), sourceLocation: sourceLocation)
        #expect(plan.cardCounts.reduce(0, +) == cards.count, sourceLocation: sourceLocation)
        var card = 0
        for (page, (layout, count)) in zip(pages, zip(plan.pages, plan.cardCounts)) {
            #expect(page.count == layout.frames.count, sourceLocation: sourceLocation)
            #expect(page == labels[card..<card + count].flatMap(\.self), sourceLocation: sourceLocation)
            card += count
        }
    }

    @Test func fullGlassOfTwoSidedCardsTakesTwoPagesAtRealSize() {
        let cards = Array(repeating: twoSided, count: glassCapacity)
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .actual, overflow: .newPage)
        #expect(plan.cardCounts == [4, 4])
        #expect(plan.pages.allSatisfy { $0.scale == 1 })
        expectCardsStayWhole(plan, cards)
    }

    @Test(arguments: [Arrangement.automatic, .stacked, .sideBySide])
    func everyArrangementKeepsBacksWithTheirFronts(_ arrangement: Arrangement) {
        for count in 5...glassCapacity {
            let cards = Array(repeating: twoSided, count: count)
            let plan = PagePlan(cards: cards, arrangement: arrangement, sizeMode: .actual, overflow: .newPage)
            #expect(plan.pages.count == 2, "\(count) cards")
            #expect(plan.pages.allSatisfy { $0.scale == 1 })
            expectCardsStayWhole(plan, cards)
        }
    }

    @Test func fullGlassOfFrontsOnlyFitsOnePage() {
        // "No back": a card takes half the room, so the whole glass fits one page at real size.
        let cards = Array(repeating: [CardGeometry.id1], count: glassCapacity)
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .actual, overflow: .newPage)
        #expect(plan.cardCounts == [glassCapacity])
        #expect(plan.pages.first?.scale == 1)
        expectCardsStayWhole(plan, cards)
    }

    @Test func fewerBacksThanFrontsStayPairedByOrderAcrossPages() {
        // Eight fronts, five backs found: the first five cards get a back, the rest are fronts only.
        let pairing = BatchPairing.pair(fronts: glassCapacity, backs: Array(0..<5))
        #expect(pairing.mismatch == 5)
        let cards = pairing.backs.map { $0 == nil ? [CardGeometry.id1] : twoSided }
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .actual, overflow: .newPage)
        #expect(plan.pages.count == 2)
        #expect(plan.pages.allSatisfy { $0.scale == 1 })
        expectCardsStayWhole(plan, cards)
    }

    @Test func shrinkPutsAFullGlassOnOnePageInsideTheMargins() throws {
        let cards = Array(repeating: twoSided, count: glassCapacity)
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .actual, overflow: .shrink)
        let page = try #require(plan.pages.first)
        #expect(plan.cardCounts == [glassCapacity])
        #expect(page.scale < 1)
        #expect(page.frames.count == 2 * glassCapacity)
        let content = page.frames.reduce(CGRect.null) { $0.union($1) }
        #expect(content.minX >= 10 - 1e-9 && content.maxX <= 200 + 1e-9, "\(content)")
        #expect(content.minY >= 10 - 1e-9 && content.maxY <= 287 + 1e-9, "\(content)")
        expectCardsStayWhole(plan, cards)
    }

    @Test func multiPagePlanBecomesAMultiPagePDF() throws {
        let side = try #require(cardImage())
        let cards = Array(repeating: [side.sizeInMillimeters, side.sizeInMillimeters], count: glassCapacity)
        let plan = PagePlan(cards: cards, arrangement: .automatic, sizeMode: .actual, overflow: .newPage)
        let images = plan.split(Array(repeating: [side, side], count: glassCapacity))
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-test-\(UUID()).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write(pages: Array(zip(images, plan.pages)).map { ($0, $1) }, to: url)
        let document = try #require(CGPDFDocument(url as CFURL))
        #expect(document.numberOfPages == plan.pages.count)
        #expect(document.numberOfPages == 2)
    }

    /// A plain ID-1 sized image at 100 dpi.
    private func cardImage() -> ScanImage? {
        let dpi = 100.0
        let width = Int((CardGeometry.id1LongSide * dpi / 25.4).rounded())
        let height = Int((CardGeometry.id1ShortSide * dpi / 25.4).rounded())
        guard let context = ScanImage.makeContext(width: width, height: height) else { return nil }
        context.setFillColor(red: 0.8, green: 0.9, blue: 0.85, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage().map { ScanImage(cgImage: $0, dpi: dpi) }
    }
}
