import CoreGraphics
import KimlikCore
import Testing
@testable import KimlikTarayici

// A recognised passport data page needs no back, but a back that was scanned anyway stays on the page,
// and a template the user chose wins over recognition.
@Test func recognisedPassportHasNoBackUnlessOneWasScanned() throws {
    let passport = CardInfo(hasBack: false)
    var frontOnly = CardEntry()
    frontOnly.images[.front] = try sideImage()
    frontOnly.recognition[.front] = passport
    #expect(frontOnly.sides == [.front])

    var withBack = frontOnly
    withBack.images[.back] = try sideImage()
    #expect(withBack.sides == [.front, .back])

    var chosen = frontOnly
    chosen.template = DocumentTemplate(name: "Card")
    #expect(chosen.sides == [.front, .back])

    #expect(CardEntry().hasBack)
}

private func sideImage() throws -> SideImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
}

// Symmetry round 2: both wheels use the tapped value even if scrollPosition still reports the old item.
@Test func wheelTapWinsOverStalePosition() {
    var wheel = GlassWheelInteraction(tap: 600, moved: true)
    #expect(wheel.settle(centred: 300, values: [300, 600]) == 600)
    #expect(wheel.settle(centred: 300, values: [300, 600]) == nil)
    wheel.moved = true
    #expect(wheel.settle(centred: 300, values: [300, 600]) == 300)
    wheel = GlassWheelInteraction(tap: 1200, moved: true)
    #expect(wheel.settle(centred: 300, values: [300, 600]) == nil)
    var untouched = GlassWheelInteraction<Int>()
    #expect(untouched.settle(centred: 300, values: [300, 600]) == nil)
}

@Test func sheetRowFitsTheWidestTitleInEverySlot() {
    #expect(GlassSheetButtonLayout.rows(widths: [70, 60, 110], available: 346, spacing: 8) == [[0, 1, 2]])
    #expect(GlassSheetButtonLayout.rows(widths: [70, 60, 110], available: 325, spacing: 8) == [[0, 1], [2]])
    #expect(GlassSheetButtonLayout.rows(widths: [170, 60, 110], available: 325, spacing: 8) == [[0], [1], [2]])
    #expect(GlassSheetButtonLayout.rows(widths: [70, 150], available: 308, spacing: 8) == [[0, 1]])
    #expect(GlassSheetButtonLayout.rows(widths: [70, 150], available: 300, spacing: 8) == [[0], [1]])
}

@Test func macWheelStepsRoundClampAndDistinguishPresses() {
    #expect(GlassWheelStep.target(index: 3, delta: 56, cell: 40, count: 7) == 2)
    #expect(GlassWheelStep.target(index: 3, delta: -104, cell: 40, count: 9) == 6)
    #expect(GlassWheelStep.target(index: 0, delta: 100, cell: 40, count: 7) == 0)
    #expect(GlassWheelStep.target(index: 6, delta: -100, cell: 40, count: 7) == 6)
    #expect(GlassWheelStep.target(index: 3, delta: 3, cell: 40, count: 7, press: 40) == 4)
    #expect(GlassWheelStep.target(index: 3, delta: 0, cell: 40, count: 7, press: 0) == 3)
    #expect(GlassWheelStep.target(index: 0, delta: -100, cell: 40, count: 0) == 0)
}

// Past the first or last value the wheel stretches only a little, never a whole slot (it ran on too far, the owner
// said); inside the values it follows the pointer exactly.
@Test func macWheelRubberBandsAtBothEnds() {
    #expect(GlassWheelStep.shown(delta: 30, index: 2, count: 5, cell: 40) == 30)
    let pastFirst = GlassWheelStep.shown(delta: 200, index: 0, count: 5, cell: 40)
    #expect(pastFirst > 0 && pastFirst < 40)
    let furtherPastFirst = GlassWheelStep.shown(delta: 400, index: 0, count: 5, cell: 40)
    #expect(furtherPastFirst > pastFirst && furtherPastFirst < 40)
    let pastLast = GlassWheelStep.shown(delta: -200, index: 4, count: 5, cell: 40)
    #expect(pastLast < 0 && pastLast > -40)
    // From the middle, the free part runs to the end, then the band starts.
    #expect(GlassWheelStep.shown(delta: 80, index: 2, count: 5, cell: 40) == 80)
    #expect(GlassWheelStep.shown(delta: 120, index: 2, count: 5, cell: 40) < 120)
}
