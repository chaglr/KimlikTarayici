import CoreGraphics
import Testing
@testable import BeamScanCore

/// Placing an ID-1 outline on the card's real edges.
struct EdgeRegistrationTests {
    let millimetre = 300.0 / 25.4

    /// From the outside in: lid, a line of shadow, a light gap, then the card. The edge is the card's, not the shadow's.
    @Test func lineOfShadowIsSkipped() throws {
        let profile = [Double](repeating: 250, count: 10) + [Double](repeating: 30, count: 6)
            + [Double](repeating: 200, count: 4) + [Double](repeating: 60, count: 20)
        let index = try #require(EdgeProfile.edgeIndex(in: profile))
        #expect(abs(index - 19.5) <= 1)
    }

    /// The lamp's soft ramp before the card is not taken for its edge.
    @Test func softRampIsSkipped() throws {
        let ramp = stride(from: 250.0, to: 210, by: -4).map { $0 }
        let profile = [Double](repeating: 250, count: 6) + ramp + [Double](repeating: 60, count: 20)
        let index = try #require(EdgeProfile.edgeIndex(in: profile))
        #expect(abs(index - Double(6 + ramp.count) + 0.5) <= 1)
    }

    /// A card drawn 0.3 mm narrow and an outline 0.5 mm to its left: the outline moves onto both real edges.
    @Test func outlineMovesOntoTheRealEdges() throws {
        let width = Int(100 * millimetre), height = Int(70 * millimetre)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.98, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.1, green: 0.2, blue: 0.4, alpha: 1)
        let card = CGRect(x: 7 * millimetre, y: 8 * millimetre, width: 85.3 * millimetre, height: 53.98 * millimetre)
        context.fill(card)
        let scan = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        let start = card.minX - 0.5 * millimetre, size = CardGeometry.id1LongSide * millimetre
        let quad = Deskew.Quad(
            topLeft: CGPoint(x: start, y: card.maxY), topRight: CGPoint(x: start + size, y: card.maxY),
            bottomLeft: CGPoint(x: start, y: card.minY), bottomRight: CGPoint(x: start + size, y: card.minY)
        )
        let placed = Deskew.registered(quad, in: scan, millimetre: millimetre).bounds
        #expect(abs(placed.minX - card.minX) < 1.5 && abs(placed.maxX - card.maxX) < 1.5)
        #expect(abs(placed.minY - card.minY) < 1.5 && abs(placed.maxY - card.maxY) < 1.5)
    }
}
