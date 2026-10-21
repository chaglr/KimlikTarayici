import CoreGraphics
import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: a recognised type suggests a template, but a template without a back (passport) is not applied when a back was scanned.
// Module: KimlikTarayici, CardEntry.autoTemplate. Existing tests: CardNameTests.swift (chosenTemplateSkipsTheNamePrompt).
// Instruction: "devam et".

@Test func passportTemplateIsNotAppliedWhenABackWasScanned() throws {
    let info = CardInfo(docType: .passport, country: "DEU")
    var withBack = CardEntry()
    withBack.images[.front] = try sideImage()
    withBack.images[.back] = try sideImage()
    #expect(withBack.autoTemplate(for: info) == nil)

    var frontOnly = CardEntry()
    frontOnly.images[.front] = try sideImage()
    #expect(frontOnly.autoTemplate(for: info)?.name == "Reisepass")
}

private func sideImage() throws -> SideImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    // Behaviour under test: the template choice. Module: KimlikTarayici (CardEntry). Instruction: "devam et".
    return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
}
