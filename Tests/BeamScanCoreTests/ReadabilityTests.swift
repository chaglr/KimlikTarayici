import CoreGraphics
import CoreImage
@testable import BeamScanCore
import Testing

// Behaviour: a cut card side that is likely blurred or shows a large glare spot gets an advisory warning; plain,
// white and normal cards never do.
// Module: BeamScanCore (Readability). Existing tests: none.
// Instruction: advisory readability check for ID cards.

/// An ID-1 card at 300 dpi: lines of dark "print" on a light tint, with a photo-sized darker box.
private func printedCard(background: CGFloat = 0.85, glare: Bool = false) throws -> ScanImage {
    let width = 1011, height = 638
    let context = try #require(ScanImage.makeContext(width: width, height: height))
    context.setFillColor(gray: background, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(gray: 0.1, alpha: 1)
    // Rows of glyph-like strokes, 2 to 4 px wide, as small text prints at 300 dpi.
    for row in 0..<12 {
        let y = 60 + row * 44
        var x = 420
        var seed = row * 7 + 3
        while x < 960 {
            seed = (seed * 1_103_515_245 + 12_345) & 0x7fff_ffff
            let stroke = 2 + seed % 3
            context.fill(CGRect(x: x, y: y, width: stroke, height: 22))
            if seed % 4 == 0 { context.fill(CGRect(x: x, y: y + 10, width: 12, height: stroke)) }
            x += stroke + 4 + seed % 6
        }
    }
    context.setFillColor(gray: 0.4, alpha: 1)
    context.fill(CGRect(x: 60, y: 80, width: 300, height: 400))
    if glare {
        context.setFillColor(gray: 1, alpha: 1)
        context.fillEllipse(in: CGRect(x: 420, y: 180, width: 300, height: 220))
    }
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}

private func blurred(_ image: ScanImage, sigma: Double) throws -> ScanImage {
    let input = CIImage(cgImage: image.cgImage)
    let output = input.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: input.extent)
    let cgImage = try #require(CIContext().createCGImage(output, from: input.extent))
    return ScanImage(cgImage: cgImage, dpi: image.dpi)
}

@Suite("Readability")
struct ReadabilityTests {
    @Test func sharpPrintDoesNotWarn() throws {
        #expect(Readability.issues(of: try printedCard()).isEmpty)
    }

    @Test func blurredPrintWarns() throws {
        #expect(Readability.issues(of: try blurred(printedCard(), sigma: 6)) == [.blur])
    }

    /// A flat side has no contrast to judge, so it is not called blurred.
    @Test func plainSideDoesNotWarn() throws {
        let context = try #require(ScanImage.makeContext(width: 1011, height: 638))
        context.setFillColor(red: 0.2, green: 0.3, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1011, height: 638))
        #expect(Readability.issues(of: ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)).isEmpty)
    }

    @Test func clippedBlobIsGlare() throws {
        #expect(Readability.issues(of: try printedCard(glare: true)) == [.glare])
    }

    /// A white card is clipped almost everywhere, in one blob reaching the edge: that is the card, not glare.
    @Test func whiteCardIsNotGlare() throws {
        #expect(Readability.issues(of: try printedCard(background: 1)).isEmpty)
    }
}
