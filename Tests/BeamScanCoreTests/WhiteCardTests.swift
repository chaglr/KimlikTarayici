import CoreGraphics
import Testing
@testable import BeamScanCore

/// A white card on the white lid shows only its print, in lines too far apart to form one blob.
struct WhiteCardTests {
    let millimetre = 75.0 / 25.4

    func box(_ x: Double, _ y: Double, _ width: Double, _ height: Double) -> CGRect {
        CGRect(x: x * millimetre, y: y * millimetre, width: width * millimetre, height: height * millimetre)
    }

    /// The lines of print on two white cards side by side, 18 mm apart, become two cards.
    @Test func linesOfPrintBecomeOneCardEach() {
        let left = [box(10, 10, 86, 8), box(12, 25, 40, 12), box(12, 40, 60, 6), box(80, 30, 10, 10)]
        let right = left.map { $0.offsetBy(dx: 104 * millimetre, dy: 0) }
        let cards = MultiCard.mergedFragments(left + right, dpi: 75).sorted { $0.minX < $1.minX }
        #expect(cards.count == 2)
        // Grown around the print to a whole card plus room, since the preview does not show where the card ends.
        #expect(cards.first.map { abs($0.width / millimetre - 89.6) < 0.1 && abs($0.height / millimetre - 57.98) < 0.1 } == true)
        #expect(cards.first.map { abs($0.midY / millimetre - 28) < 0.1 } == true)
    }

    /// A white card whose outline shows (its box a little over ID-1 with the padding) keeps its print inside it: the
    /// lines of print are not grown into a second card on top of it.
    @Test func printInsideAnOutlineIsNotASecondCard() {
        let outline = box(15.8, 16.9, 92.0, 58.5)
        let print = [box(55.9, 19.2, 42.6, 11.4), box(23.3, 35.8, 30.7, 16.6), box(94.6, 37.3, 6.2, 11.4)]
        #expect(MultiCard.mergedFragments([outline] + print, dpi: 75) == [outline])
    }

    /// A card that shows as one blob keeps its box.
    @Test func wholeCardKeepsItsBox() {
        #expect(MultiCard.mergedFragments([box(10, 10, 80, 50)], dpi: 75) == [box(10, 10, 80, 50)])
    }

    /// A card 8 mm below another is not joined to it: together they are far larger than a card.
    @Test func neighbouringCardsStayApart() {
        let cards = MultiCard.mergedFragments([box(10, 10, 86, 54), box(10, 70, 86, 54)], dpi: 75)
        #expect(cards.count == 2)
    }
}
