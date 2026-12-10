import CoreGraphics
import Foundation
import Testing
@testable import BeamScanCore

struct PaperTests {
    private static let id1 = CGSize(width: 85.6, height: 53.98)

    /// Filling the page enlarges the cards to the margins but keeps the real-size page split.
    @Test func fillsPageEnlargesCardsAndKeepsPaging() {
        let single = PageLayout(sizes: [Self.id1, Self.id1], arrangement: .automatic, fillsPage: true)
        #expect(single.scale > 1)
        let printable = PageLayout.defaultMargin - 0.001...PageLayout.a4.width - PageLayout.defaultMargin + 0.001
        let bounds = single.frames.reduce(CGRect.null) { $0.union($1) }
        #expect(printable.contains(bounds.minX) && printable.contains(bounds.maxX))
        #expect(abs(single.frames[0].width / single.frames[0].height - Self.id1.width / Self.id1.height) < 0.001)

        let cards = Array(repeating: [Self.id1, Self.id1], count: 6)
        let real = PagePlan(cards: cards, arrangement: .automatic)
        let filled = PagePlan(cards: cards, arrangement: .automatic, fillsPage: true)
        #expect(filled.cardCounts == real.cardCounts)
        #expect(filled.pages.allSatisfy { $0.scale >= 1 })
    }

    @Test(arguments: [Arrangement.stacked, .automatic])
    func fourCardsWithBacksFitOnLetterAtRealSize(arrangement: Arrangement) throws {
        let plan = PagePlan(cards: Array(repeating: [Self.id1, Self.id1], count: 4), arrangement: arrangement,
                            page: Paper.letter.size)
        #expect(plan.pages.count == 1)
        let page = try #require(plan.pages.first)
        #expect(page.page == PageLayout.letter)
        #expect(page.scale == 1)
        #expect(page.frames.count == 8)
        let printable = CGRect(origin: .zero, size: PageLayout.letter).insetBy(dx: PageLayout.defaultMargin, dy: PageLayout.defaultMargin)
        for frame in page.frames {
            #expect(abs(frame.width - Self.id1.width) < 0.001 && abs(frame.height - Self.id1.height) < 0.001)
            #expect(printable.insetBy(dx: -0.001, dy: -0.001).contains(frame))
        }
    }

    /// A5 takes one card with its back, at real size and inside the margins; the next card starts a new page.
    @Test func a5HoldsOneCardWithItsBackAtRealSize() throws {
        let plan = PagePlan(cards: Array(repeating: [Self.id1, Self.id1], count: 2), arrangement: .automatic,
                            page: Paper.a5.size)
        #expect(plan.cardCounts == [1, 1])
        let page = try #require(plan.pages.first)
        #expect(page.page == PageLayout.a5)
        #expect(page.scale == 1)
        let printable = CGRect(origin: .zero, size: PageLayout.a5).insetBy(dx: PageLayout.defaultMargin, dy: PageLayout.defaultMargin)
        #expect(page.frames.allSatisfy { printable.insetBy(dx: -0.001, dy: -0.001).contains($0) })
    }

    @Test func defaultPaperFollowsMeasurementSystem() {
        #expect(Paper.default(for: Locale(identifier: "en_US")) == .letter)
        #expect(Paper.default(for: Locale(identifier: "en_GB")) == .a4)
        #expect(Paper.default(for: Locale(identifier: "tr_TR")) == .a4)
    }

    @Test func watermarkChangesPixelsButNotSize() throws {
        let context = try #require(ScanImage.makeContext(width: 1011, height: 638))
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 1011, height: 638))
        let card = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        let marked = try #require(card.watermarked("Copy only for the bank · 29.10.2026"))
        #expect(marked.pixelSize == card.pixelSize)
        #expect(marked.dpi == card.dpi)
        #expect(marked.jpegData(quality: 0.95) != card.jpegData(quality: 0.95))
    }

    /// Boxes are drawn with a top-left origin: the one near the top blacks out the top only, and one past the edge is clipped.
    @Test func redactionBlacksOutOnlyTheBoxes() throws {
        let (width, height) = (200, 100)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 0.5, blue: 0.25, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let card = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        let boxes = [CGRect(x: 10, y: 5, width: 40, height: 20), CGRect(x: 180, y: 90, width: 50, height: 50)]
        let redacted = try #require(card.redacted(boxes))
        #expect(redacted.pixelSize == card.pixelSize)
        #expect(redacted.dpi == card.dpi)
        // Rows start at the top; RGBA bytes.
        let bytes = try #require(redacted.cgImage.dataProvider?.data as Data?)
        let rowBytes = redacted.cgImage.bytesPerRow
        func pixel(_ x: Int, _ y: Int) -> [UInt8] { Array(bytes[(y * rowBytes + x * 4)..<(y * rowBytes + x * 4 + 4)]) }
        let black: [UInt8] = [0, 0, 0, 255]
        let original = pixel(100, 50)
        #expect(original != black)
        #expect(pixel(10, 5) == black)
        #expect(pixel(49, 24) == black)
        #expect(pixel(199, 99) == black)
        #expect(pixel(30, 15) == black)
        // The same spot mirrored vertically, and the pixels just beside the box, keep their colour.
        #expect(pixel(30, height - 1 - 15) == original)
        #expect(pixel(50, 15) == original)
        #expect(pixel(30, 25) == original)
        #expect(pixel(179, 99) == original)
    }
}
