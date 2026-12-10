import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

/// Where a card lies on the glass: centre in millimetres from the top-left corner, and its tilt.
private struct Placement {
    let x: Double, y: Double, degrees: Double
}

/// Pale ID cards drawn at `dpi` onto a canvas that shows the glass from `origin` (pixels at that dpi) on.
private func render(
    cards: [Placement], dpi: Double, origin: CGPoint = .zero, size: CGSize, dust: Bool = false
) -> ScanImage {
    let millimetre = dpi / 25.4
    let width = Int(size.width), height = Int(size.height)
    let context = ScanImage.makeContext(width: width, height: height)!
    context.setFillColor(gray: 0.99, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for card in cards {
        context.saveGState()
        context.translateBy(x: card.x * millimetre - origin.x, y: Double(height) - (card.y * millimetre - origin.y))
        context.rotate(by: card.degrees * .pi / 180)
        let cardSize = CGSize(width: 85.6 * millimetre, height: 53.98 * millimetre)
        context.setFillColor(red: 0.88, green: 0.93, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: -cardSize.width / 2, y: -cardSize.height / 2, width: cardSize.width, height: cardSize.height))
        let inset = 5 * millimetre
        context.setFillColor(red: 0.35, green: 0.35, blue: 0.6, alpha: 1)
        context.fill(CGRect(
            x: -cardSize.width / 2 + inset, y: -cardSize.height / 2 + inset,
            width: cardSize.width - 2 * inset, height: cardSize.height - 2 * inset
        ))
        context.restoreGState()
    }
    if dust {
        context.setFillColor(gray: 0.2, alpha: 1)
        for (x, y) in [(20.0, 30.0), (180.0, 250.0), (150.0, 40.0)] {
            context.fillEllipse(in: CGRect(x: x * dpi / 25.4, y: y * dpi / 25.4, width: 2, height: 2))
        }
    }
    return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
}

/// 75 dpi preview of the whole A4 glass.
private func glassPreview(cards: [Placement], dust: Bool = false) -> ScanImage {
    render(cards: cards, dpi: 75, size: CGSize(width: 620, height: 877), dust: dust)
}

private let previewDPI = 75.0
private let cardMillimetres = (long: 85.6, short: 53.98)

@Suite("Several cards on the glass", .serialized)
struct MultiCardTests {
    // MARK: Detection and ordering

    /// The HP OfficeJet 5200's preview has thin dark lines at its edges (the glass frame). A dark card 2.7 mm from
    /// the left edge joined them into one blob as big as the glass: that "card" was cropped as a copy of another.
    @Test func darkCardNearTheFrameIsItsOwnCard() {
        let millimetre = previewDPI / 25.4
        let context = ScanImage.makeContext(width: 637, height: 877)!
        context.setFillColor(gray: 0.99, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 637, height: 877))
        context.setFillColor(gray: 0.05, alpha: 1)
        // Frame as measured: 4 rows on top, 2 columns on the left, 1 row at the bottom (y up in the context).
        context.fill([CGRect(x: 0, y: 873, width: 637, height: 4), CGRect(x: 0, y: 0, width: 2, height: 877),
                      CGRect(x: 0, y: 0, width: 637, height: 1)])
        // The frame fades over a third column (mean 215 there), which survives the silhouette's 2 px skip.
        context.setFillColor(gray: 0.8, alpha: 1)
        context.fill(CGRect(x: 2, y: 0, width: 1, height: 873))
        // A navy bank card 2.7 mm from the left edge, near the bottom, and a pale card at the top.
        context.setFillColor(red: 0.12, green: 0.12, blue: 0.4, alpha: 1)
        context.fill(CGRect(x: 2.7 * millimetre, y: 20 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre))
        context.setFillColor(red: 0.35, green: 0.35, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: 110 * millimetre, y: 230 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre))
        let preview = ScanImage(cgImage: context.makeImage()!, dpi: previewDPI)

        // Both paths: the app reads the cards from `AutoCrop.analyse`, which once kept the frame and found a 7th card.
        for rects in [MultiCard.detectCards(in: preview), AutoCrop.analyse(preview).cardRects] {
            #expect(rects.count == 2)
            #expect(rects.allSatisfy { $0.width < 1.3 * 85.6 * millimetre && $0.height < 1.3 * 85.6 * millimetre })
        }
    }

    /// A card near the glass's left edge: its crop starts at the edge, where the HP shows the dark frame. Joined to
    /// it, the card's outline ran the crop's full height (64 mm for a 54 mm card) and kept a strip of lid.
    @Test func cropAtTheGlassEdgeLeavesTheFrameOut() {
        let dpi = 300.0, millimetre = dpi / 25.4
        let width = Int(110 * millimetre), height = Int(80 * millimetre)
        let context = ScanImage.makeContext(width: width, height: height)!
        context.setFillColor(gray: 0.99, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0.05, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 10, height: height))
        context.setFillColor(red: 0.12, green: 0.12, blue: 0.4, alpha: 1)
        context.fill(CGRect(x: 1.7 * millimetre, y: 10 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre))
        let scan = ScanImage(cgImage: context.makeImage()!, dpi: dpi)
        // The preview rectangle (75 dpi, top-left origin) of that card, as detection pads it.
        let rect = CGRect(x: 4, y: (80 - 10 - 53.98) * 75 / 25.4 - 2, width: 256, height: 164)
        let region = CGRect(x: 0, y: 0, width: width, height: height)

        let crop = MultiCard.crops(of: [rect], previewDPI: previewDPI, from: scan, region: region)[0]
        let size = Deskew.extractCard(from: crop, fixUpsideDown: false).cardSize
        #expect(size.map { abs($0.height - 53.98) < 2 && abs($0.width - 85.6) < 3 } == true)
    }

    /// An ID-1 card always has the same shape. Its shadow on the lid made the outline 0.5–2 mm too big on the HP, so
    /// a strip of lid stayed along the edges; a card measured close to ID-1 is cut at exactly ID-1 size.
    @Test func cardMeasuredNearID1IsCutAtExactlyID1() throws {
        let dpi = 300.0, millimetre = dpi / 25.4
        let width = Int(100 * millimetre), height = Int(70 * millimetre)
        let context = ScanImage.makeContext(width: width, height: height)!
        context.setFillColor(gray: 0.99, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let card = CGRect(x: 7 * millimetre, y: 8 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre)
        // A soft grey shadow 0.8 mm wide around the card, as the scanner's light casts it.
        context.setFillColor(gray: 0.85, alpha: 1)
        context.fill(card.insetBy(dx: -0.8 * millimetre, dy: -0.8 * millimetre))
        context.setFillColor(red: 0.35, green: 0.35, blue: 0.6, alpha: 1)
        context.fill(card)
        let image = ScanImage(cgImage: context.makeImage()!, dpi: dpi)

        let extracted = Deskew.extractCard(from: image, fixUpsideDown: false)
        let size = try #require(extracted.cardSize)
        #expect(abs(size.width - 85.6) < 0.05 && abs(size.height - 53.98) < 0.05)
        // The cut-out is the card plus the margin, not the shadow.
        let margin = 2 * ScanTuning.cardMarginMillimetres * millimetre
        #expect(abs(Double(extracted.image.cgImage.width) - (85.6 * millimetre + margin)) < 3)
    }

    /// A pale corner reads as lid along the corner's diagonal, so the measured rounding came out far too big and
    /// the corner was cut off. It is never more than ISO 7810 allows.
    @Test func cornerRoundingIsNeverMoreThanACardHas() throws {
        let dpi = 300.0, millimetre = dpi / 25.4
        let margin = 0.3 * millimetre, inset = Int(margin)
        let card = CGSize(width: 85.6 * millimetre, height: 53.98 * millimetre)
        let width = Int(card.width) + 2 * inset, height = Int(card.height) + 2 * inset
        let context = ScanImage.makeContext(width: width, height: height)!
        context.setFillColor(gray: 0.99, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0.8, alpha: 1)
        context.fill(CGRect(x: inset, y: inset, width: Int(card.width), height: Int(card.height)))
        // Pale print in the corners, as on many white cards: nearly the lid's colour.
        context.setFillColor(gray: 0.985, alpha: 1)
        let pale = 6 * millimetre
        for (x, y) in [(inset, inset), (width - inset - Int(pale), inset), (inset, height - inset - Int(pale)),
                       (width - inset - Int(pale), height - inset - Int(pale))] {
            context.fill(CGRect(x: Double(x), y: Double(y), width: pale, height: pale))
        }
        let image = ScanImage(cgImage: context.makeImage()!, dpi: dpi)

        let cleared = try #require(Deskew.clearingLid(around: image, margin: margin))
        // Just inside a 3.48 mm rounding, on the top-left corner's diagonal: card, not cleared.
        let step = inset + Int((3.48 * (1 - 1 / 2.squareRoot()) + 0.3) * millimetre)
        let pixel = try #require(cleared.cgImage.dataProvider?.data as Data?)
        let bytesPerRow = cleared.cgImage.bytesPerRow
        #expect(pixel[step * bytesPerRow + step * 4 + 3] == 255)
    }

    @Test func fourStackedCardsComeBackTopToBottom() {
        let cards = [
            Placement(x: 105, y: 36, degrees: 3), Placement(x: 105, y: 106, degrees: -6),
            Placement(x: 105, y: 176, degrees: 8), Placement(x: 105, y: 246, degrees: 0)
        ]
        let rects = MultiCard.detectCards(in: glassPreview(cards: cards))
        #expect(rects.count == 4)
        #expect(rects.map(\.midY) == rects.map(\.midY).sorted())
        for (rect, card) in zip(rects, cards) {
            #expect(abs(rect.midY - card.y * 75 / 25.4) < 15)
            #expect(abs(rect.midX - card.x * 75 / 25.4) < 15)
        }
    }

    @Test func twoByTwoGridReadsRowsLeftToRight() {
        let topLeft = Placement(x: 60, y: 50, degrees: 2), topRight = Placement(x: 160, y: 50, degrees: -4)
        let bottomLeft = Placement(x: 60, y: 130, degrees: 5), bottomRight = Placement(x: 160, y: 130, degrees: 0)
        // Hand the placements over shuffled: the order must come from the geometry only.
        let rects = MultiCard.detectCards(in: glassPreview(cards: [bottomRight, topLeft, bottomLeft, topRight]))
        #expect(rects.count == 4)
        let expected = [topLeft, topRight, bottomLeft, bottomRight]
        for (rect, card) in zip(rects, expected) {
            #expect(abs(rect.midX - card.x * 75 / 25.4) < 15)
            #expect(abs(rect.midY - card.y * 75 / 25.4) < 15)
        }
    }

    @Test func rightCardSittingHigherStaysAfterTheLeftOne() {
        // Right card 6 mm higher; rows still overlap vertically.
        let left = Placement(x: 60, y: 100, degrees: 0), right = Placement(x: 160, y: 94, degrees: 0)
        let rects = MultiCard.detectCards(in: glassPreview(cards: [right, left]))
        #expect(rects.count == 2)
        #expect(rects[0].midX < rects[1].midX)
        #expect(rects[0].midY > rects[1].midY, "left card is the lower one here")
    }

    @Test func dustAloneDoesNotMakeACard() {
        let rects = MultiCard.detectCards(in: glassPreview(cards: [Placement(x: 100, y: 120, degrees: 10)], dust: true))
        #expect(rects.count == 1)
    }

    @Test func emptyGlassHasNoCards() {
        #expect(MultiCard.detectCards(in: glassPreview(cards: [])).isEmpty)
        #expect(MultiCard.detectCards(in: glassPreview(cards: [], dust: true)).isEmpty)
    }

    // MARK: Scan region

    @Test func scanRegionIsTheUnionPlusPaddingInWholeNumbers() throws {
        let rects = [CGRect(x: 100.3, y: 120.7, width: 253.1, height: 160.4), CGRect(x: 120, y: 400.2, width: 253, height: 160)]
        let region = try #require(MultiCard.scanRegion(for: rects, previewDPI: 75, paddingMillimetres: 4))
        let union = rects[0].union(rects[1])
        let pad = 4 / 25.4 * 300
        #expect(region.minX <= union.minX * 4 - pad + 0.001)
        #expect(region.minY <= union.minY * 4 - pad + 0.001)
        #expect(region.maxX >= union.maxX * 4 + pad - 1.001)
        #expect(region.maxY >= union.maxY * 4 + pad - 1.001)
        #expect(region.width < union.width * 4 + 2 * pad + 3)
        for value in [region.minX, region.minY, region.width, region.height] {
            #expect(value == value.rounded())
        }
    }

    @Test func scanRegionNeverStartsBeforeTheGlassOrigin() throws {
        let region = try #require(MultiCard.scanRegion(for: [CGRect(x: 3, y: 2, width: 250, height: 160)], previewDPI: 75))
        #expect(region.minX == 0 && region.minY == 0)
        #expect(region.width > 0 && region.height > 0)
        #expect(MultiCard.scanRegion(for: [], previewDPI: 75) == nil)
    }

    // MARK: End to end

    /// Detects on the preview, scans the region at 300 dpi, cuts and straightens each card.
    private func endToEnd(_ cards: [Placement]) throws -> (rects: [CGRect], extracted: [ExtractedCard]) {
        let rects = MultiCard.detectCards(in: glassPreview(cards: cards))
        let region = try #require(MultiCard.scanRegion(for: rects, previewDPI: previewDPI))
        let scan = render(cards: cards, dpi: 300, origin: region.origin, size: region.size)
        let crops = MultiCard.crops(of: rects, previewDPI: previewDPI, from: scan, region: region)
        #expect(crops.count == rects.count)
        return (rects, crops.map { Deskew.extractCard(from: $0) })
    }

    private func expectCardSized(_ extracted: [ExtractedCard], sourceLocation: SourceLocation = #_sourceLocation) {
        for card in extracted {
            let size = card.cardSize ?? .zero
            let (long, short) = (max(size.width, size.height), min(size.width, size.height))
            #expect(abs(long - cardMillimetres.long) < 1.5, sourceLocation: sourceLocation)
            #expect(abs(short - cardMillimetres.short) < 1.5, sourceLocation: sourceLocation)
        }
    }

    @Test func stackedCardsTenMillimetresApartAreCutAndStraightened() throws {
        // Centres 64 mm apart vertically: 10 mm of bare glass between the (untilted) edges.
        let cards = (0..<4).map { Placement(x: 105, y: 40 + 64 * Double($0), degrees: [4, -7, 0, 8][$0]) }
        let (rects, extracted) = try endToEnd(cards)
        #expect(rects.count == 4)
        expectCardSized(extracted)
    }

    @Test func gridCardsTenMillimetresApartAreCutAndStraightened() throws {
        let cards = [
            Placement(x: 50, y: 50, degrees: 3), Placement(x: 146, y: 50, degrees: -3),
            Placement(x: 50, y: 114, degrees: 0), Placement(x: 146, y: 114, degrees: 6)
        ]
        let (rects, extracted) = try endToEnd(cards)
        #expect(rects.count == 4)
        expectCardSized(extracted)
    }

    @Test func fullGlassOfEightCardsIsFoundCutAndKeptInReadingOrder() throws {
        // The most the A4 glass holds: two columns of four, 10 mm apart, 4 mm or more from every edge.
        let columns = [50.0, 150.0], rows = [33.0, 98.0, 163.0, 228.0]
        let cards = rows.enumerated().flatMap { row, y in
            columns.enumerated().map { column, x in Placement(x: x, y: y, degrees: Double((row * 2 + column) % 5) - 2) }
        }
        // Shuffled: the order must come from the geometry only.
        let (rects, extracted) = try endToEnd(Array(cards.reversed()))
        #expect(rects.count == 8)
        for (rect, card) in zip(rects, cards) {
            #expect(abs(rect.midX - card.x * 75 / 25.4) < 15)
            #expect(abs(rect.midY - card.y * 75 / 25.4) < 15)
        }
        expectCardSized(extracted)
    }

    @Test func eachCropHoldsOnlyItsOwnCard() throws {
        let cards = [Placement(x: 105, y: 40, degrees: 2), Placement(x: 105, y: 104, degrees: -2)]
        let (_, extracted) = try endToEnd(cards)
        for card in extracted {
            // Straightened result is the card plus a small margin: nowhere near two cards tall.
            let size = card.image.sizeInMillimeters
            #expect(size.height < 70 || size.width < 70 || max(size.width, size.height) < 100)
            #expect(max(size.width, size.height) < 85.6 + 12)
            #expect(min(size.width, size.height) < 53.98 + 12)
        }
    }

    // MARK: Minimum gap

    @Test func cardsSeparatedByAtLeastTenMillimetresAreNotMerged() {
        for gap in [10.0, 12.0, 15.0] {
            let step = 53.98 + gap
            let cards = [Placement(x: 105, y: 40, degrees: 0), Placement(x: 105, y: 40 + step, degrees: 0)]
            #expect(MultiCard.detectCards(in: glassPreview(cards: cards)).count == 2, "gap \(gap) mm")
        }
    }

    @Test func reportMinimumGap() {
        var smallest: Double?
        for gap in stride(from: 1.0, through: 10.0, by: 1.0) {
            let cards = [Placement(x: 105, y: 40, degrees: 0), Placement(x: 105, y: 40 + 53.98 + gap, degrees: 0)]
            if MultiCard.detectCards(in: glassPreview(cards: cards)).count == 2 { smallest = gap; break }
        }
        print("MINIMUM GAP (mm, untilted, detection only):", smallest as Any)
        #expect(smallest != nil)
        #expect((smallest ?? 99) <= 10)
    }
}

@Suite("Front and back on one page")
struct FrontAndBackTests {
    @Test func twoCardsOnOnePageAreFrontAndBackInReadingOrder() {
        // Front on the left, back on the right, as a scanner places them side by side.
        let page = render(
            cards: [Placement(x: 60, y: 105, degrees: 0), Placement(x: 150, y: 105, degrees: 0)],
            dpi: 150, size: CGSize(width: 1240, height: 1754)
        )
        let pairs = MultiCard.cardSides(in: page)
        #expect(pairs.count == 1)
        let pair = pairs[0]
        #expect(pair.back != nil)
        #expect(pair.back.map { pair.front.midX < $0.midX } == true)
    }

    @Test func oneCardIsAFrontWithoutBack() {
        let page = render(cards: [Placement(x: 105, y: 150, degrees: 0)], dpi: 150, size: CGSize(width: 1240, height: 1754))
        let pairs = MultiCard.cardSides(in: page)
        #expect(pairs.count == 1)
        #expect(pairs[0].back == nil)
    }

    @Test func fourCardsMakeTwoIDs() {
        let page = render(
            cards: [
                Placement(x: 60, y: 60, degrees: 0), Placement(x: 150, y: 60, degrees: 0),
                Placement(x: 60, y: 160, degrees: 0), Placement(x: 150, y: 160, degrees: 0)
            ],
            dpi: 150, size: CGSize(width: 1240, height: 1754)
        )
        #expect(MultiCard.cardSides(in: page).count == 2)
    }

    @Test func overlappingDetectionsCountOnce() {
        let card = CGRect(x: 100, y: 100, width: 400, height: 250)
        let shifted = card.offsetBy(dx: 6, dy: 4)
        let other = CGRect(x: 600, y: 100, width: 400, height: 250)
        let rects = MultiCard.distinct([card, shifted, other])
        #expect(rects == [card, other])
        #expect(MultiCard.pairSides(rects).count == 1)
    }
}

@Suite("Real A4 page at 300 dpi")
struct A4PageDetectionTests {
    @Test func oneCardOnA4At300DPIIsFound() {
        let page = render(
            cards: [Placement(x: 105, y: 148, degrees: 0)], dpi: 300, size: CGSize(width: 2481, height: 3508)
        )
        let rects = MultiCard.detectCards(in: page)
        #expect(rects.count == 1)
    }

    @Test func twoCardsOnA4At300DPIArePaired() {
        let page = render(
            cards: [Placement(x: 60, y: 148, degrees: 0), Placement(x: 150, y: 148, degrees: 0)],
            dpi: 300, size: CGSize(width: 2481, height: 3508)
        )
        #expect(MultiCard.cardSides(in: page).count == 1)
        #expect(MultiCard.cardSides(in: page).first?.back != nil)
    }
}

@Suite("Cut-out card size")
struct CardCutOutSizeTests {
    @Test func tiltedCardIsCutAtItsMeasuredSize() throws {
        // A tilted card on a 300 dpi A4 page: the cut-out is the card's own size plus the margin, within 0.5 mm.
        let page = render(
            cards: [Placement(x: 105, y: 148, degrees: 4)], dpi: 300, size: CGSize(width: 2481, height: 3508)
        )
        let rect = try #require(MultiCard.detectCards(in: page).first)
        // The region is scanned with the same padding as in the app, so the whole card is on it.
        let padding = ScanTuning.scanRegionPaddingMillimetres * 300 / 25.4
        let crop = try #require(page.cropped(to: rect.insetBy(dx: -padding, dy: -padding)))
        let card = Deskew.extractCard(from: crop)
        let widthMillimetres = Double(card.image.pixelSize.width) / card.image.dpi * 25.4
        let heightMillimetres = Double(card.image.pixelSize.height) / card.image.dpi * 25.4
        let margin = 2 * ScanTuning.cardMarginMillimetres
        #expect(abs(widthMillimetres - (CardGeometry.id1LongSide + margin)) < 0.5, "width \(widthMillimetres)")
        #expect(abs(heightMillimetres - (CardGeometry.id1ShortSide + margin)) < 0.5, "height \(heightMillimetres)")
    }
}
