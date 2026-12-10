import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

/// Where a card lies on the glass: centre in millimetres from the top-left corner, and its tilt.
private struct Placement {
    let x: Double, y: Double, degrees: Double
}

/// A 75 dpi preview of the whole A4 glass with pale ID cards drawn at the given placements.
private func glassPreview(cards: [Placement], background: Double = 0.99, dust: Bool = false) -> ScanImage {
    let dpi = 75.0, millimetre = dpi / 25.4, width = 620, height = 877
    let context = ScanImage.makeContext(width: width, height: height)!
    context.setFillColor(gray: background, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    for card in cards {
        context.saveGState()
        context.translateBy(x: card.x * millimetre, y: Double(height) - card.y * millimetre)
        context.rotate(by: card.degrees * .pi / 180)
        let size = CGSize(width: 85.6 * millimetre, height: 53.98 * millimetre)
        context.setFillColor(red: 0.88, green: 0.93, blue: 0.9, alpha: 1)
        context.fill(CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        context.setFillColor(red: 0.35, green: 0.35, blue: 0.6, alpha: 1)
        context.fill(CGRect(x: -size.width / 2 + 15, y: -size.height / 2 + 15, width: size.width - 30, height: size.height - 30))
        context.restoreGState()
    }
    if dust {
        context.setFillColor(gray: 0.2, alpha: 1)
        for (x, y) in [(20.0, 30.0), (180.0, 250.0), (150.0, 40.0)] {
            context.fillEllipse(in: CGRect(x: x * millimetre, y: y * millimetre, width: 2, height: 2))
        }
    }
    return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
}

@Suite("Glass edge cases", .serialized)
struct GlassEdgeCaseTests {
    @Test func singleCardWithDustRaisesNoWarning() throws {
        let preview = glassPreview(cards: [Placement(x: 100, y: 120, degrees: 12)], dust: true)
        #expect(AutoCrop.glassWarnings(in: preview).isEmpty)
        let rect = try #require(AutoCrop.detectCard(in: preview))
        #expect(rect.width / 75 * 25.4 < 105, "dust must not widen the card box")
    }

    @Test func twoCardsOnTheGlassAreReported() {
        let preview = glassPreview(cards: [Placement(x: 60, y: 60, degrees: 0), Placement(x: 140, y: 200, degrees: 20)])
        #expect(AutoCrop.glassWarnings(in: preview) == [.severalObjects])
    }

    @Test func openLidIsReported() {
        let preview = glassPreview(cards: [Placement(x: 100, y: 120, degrees: 5)], background: 0.12)
        #expect(AutoCrop.glassWarnings(in: preview).contains(.lidOpen))
    }

    /// Scanners whose lid is not white: the card is found where it lies, on a light grey lid (the card's pale border
    /// is lighter than the lid there), on a mid grey one and on a dark one.
    @Test(arguments: [0.82, 0.6, 0.15])
    func cardIsFoundOnALidThatIsNotWhite(background: Double) throws {
        let preview = glassPreview(cards: [Placement(x: 100, y: 120, degrees: 5)], background: background)
        let rect = try #require(AutoCrop.detectCard(in: preview))
        let millimetre = 75 / 25.4
        #expect(abs(rect.midX - 100 * millimetre) < 6)
        #expect(abs(rect.midY - 120 * millimetre) < 6)
        // Card-sized: 85.6 × 54 mm turned 5°, so a little larger than the card itself.
        #expect(abs(rect.width / millimetre - 90) < 8)
        let two = glassPreview(cards: [Placement(x: 70, y: 60, degrees: 0), Placement(x: 70, y: 150, degrees: 0)], background: background)
        #expect(MultiCard.detectCards(in: two).count == 2)
    }

    @Test func emptyGlassHasNoCardAndNoWarning() {
        let preview = glassPreview(cards: [])
        #expect(AutoCrop.detectCard(in: preview) == nil)
        #expect(AutoCrop.glassWarnings(in: preview).isEmpty)
    }

    @Test func cardAtTheGlassEdgeNamesThatEdge() throws {
        // Card centre 40 mm from the left: its left edge sits right on the glass edge.
        let preview = glassPreview(cards: [Placement(x: 42.5, y: 150, degrees: 0)])
        let rect = try #require(AutoCrop.detectCard(in: preview))
        #expect(AutoCrop.touchedEdges(rect, of: preview) == [.left])
    }

    @Test func analyseMatchesTheSeparateFunctions() {
        let previews = [
            glassPreview(cards: [Placement(x: 100, y: 120, degrees: 12)], dust: true),
            glassPreview(cards: [Placement(x: 60, y: 60, degrees: 0), Placement(x: 140, y: 200, degrees: 20)]),
            glassPreview(cards: [Placement(x: 100, y: 120, degrees: 5)], background: 0.12),
            glassPreview(cards: [])
        ]
        for preview in previews {
            let analysis = AutoCrop.analyse(preview)
            #expect(analysis.cardRect == AutoCrop.detectCard(in: preview))
            #expect(analysis.cardRects == MultiCard.detectCards(in: preview))
            #expect(analysis.warnings == AutoCrop.glassWarnings(in: preview))
        }
    }

    @Test func warningAndEdgeIdsAreStable() {
        #expect(AutoCrop.GlassWarning.lidOpen.rawValue == "lidOpen")
        #expect(AutoCrop.Edge.left.rawValue == "left")
    }
}
