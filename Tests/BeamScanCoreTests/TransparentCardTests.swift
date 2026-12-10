import CoreGraphics
import Testing
@testable import BeamScanCore

// Behaviour: transparent pixels of a PNG are not ink; only the card is found on a transparent background.
// Module: BeamScanCore (MultiCard.detectCards, darkestDownscale). Existing tests: MultiCardTests.swift (white glass).
// Instruction: "devam et".

@Test func transparentBackgroundIsNotMistakenForACard() throws {
    let width = 1200, height = 1800
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    // Nothing is drawn outside the card: those pixels stay fully transparent.
    context.setFillColor(red: 0.15, green: 0.2, blue: 0.4, alpha: 1)
    context.fill(CGRect(x: 300, y: 500, width: 600, height: 380))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)

    let cards = MultiCard.detectCards(in: image)

    #expect(cards.count == 1)
    #expect((cards.first?.width ?? 0) < CGFloat(width) * 0.8)
}
