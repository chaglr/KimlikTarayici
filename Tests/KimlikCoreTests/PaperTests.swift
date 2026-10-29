import CoreGraphics
import Foundation
import Testing
@testable import KimlikCore

struct PaperTests {
    private static let id1 = CGSize(width: 85.6, height: 53.98)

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
}
