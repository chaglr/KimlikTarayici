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
