import CoreGraphics
import CoreText
import Foundation
@testable import BeamScanCore
import Testing

/// White glass at 300 dpi with a rounded ID-1 card rotated by `degrees`, optionally with printed text.
private func tiltedCardScan(
    degrees: Double, text: String? = nil, specks: Bool = false,
    size: CGSize = CGSize(width: 85.6, height: 53.98), body: CGColor? = nil
) -> ScanImage {
    let dpi = 300.0, width = 1600, height = 1600
    let context = ScanImage.makeContext(width: width, height: height)!
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let card = CGSize(width: size.width / 25.4 * dpi, height: size.height / 25.4 * dpi)
    context.translateBy(x: Double(width) / 2, y: Double(height) / 2)
    context.rotate(by: degrees * .pi / 180)
    context.setFillColor(body ?? CGColor(red: 0.55, green: 0.7, blue: 0.85, alpha: 1))
    // ISO ID-1 cards have corners rounded with a 3.18 mm radius.
    let radius = 3.18 / 25.4 * dpi
    context.addPath(CGPath(
        roundedRect: CGRect(x: -card.width / 2, y: -card.height / 2, width: card.width, height: card.height),
        cornerWidth: radius, cornerHeight: radius, transform: nil
    ))
    context.fillPath()
    if specks {
        // Dust 4–7 mm outside the card on several sides, like the real scan that cut a corner.
        context.setFillColor(gray: 0.1, alpha: 1)
        let millimetre = dpi / 25.4
        for (along, across) in [(0.0, 34.0), (-30.0, 33.0), (49.0, 10.0), (-48.0, -20.0), (20.0, -31.0)] {
            context.fillEllipse(in: CGRect(
                x: along * millimetre, y: across * millimetre, width: 0.8 * millimetre, height: 0.8 * millimetre
            ))
        }
        context.setFillColor(red: 0.55, green: 0.7, blue: 0.85, alpha: 1)
    }
    if let text {
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 46, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
        ]
        for (row, line) in text.split(separator: "\n").enumerated() {
            let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: String(line), attributes: attributes))
            context.textPosition = CGPoint(x: -card.width / 2 + 40, y: card.height / 2 - 90 - Double(row) * 70)
            CTLineDraw(ctLine, context)
        }
    }
    return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
}

/// Alpha of one pixel, read from a premultiplied RGBA copy of the image.
private func alpha(_ image: CGImage, x: Int, y: Int) -> UInt8 {
    let width = image.width, height = image.height
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    bytes.withUnsafeMutableBytes { raw in
        let context = CGContext(
            data: raw.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return bytes[(y * width + x) * 4 + 3]
}

private func averageBrightness(_ image: ScanImage) -> Double {
    let context = CGContext(
        data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    )!
    context.draw(image.cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    return Double(context.data!.load(as: UInt8.self)) / 255
}

// Vision blocks its caller while it uses Swift's shared thread pool itself; serialise to avoid exhausting it.
@Suite("Deskew", .serialized)
struct DeskewTests {
    @Test(arguments: [-90.0, -50.0, -6.0, -2.5, 3.0, 7.0, 39.0, 52.0, 90.0])
    func tiltedCardComesOutStraightLandscapeAtRealSize(degrees: Double) {
        let result = Deskew.extractCard(from: tiltedCardScan(degrees: degrees), margin: 0)
        #expect(result.foundEdges)
        // The long edge goes back to horizontal, even past 45°, so the card always ends up landscape.
        #expect(abs(abs(result.correctedAngle) - abs(degrees)) < 1, "angle \(result.correctedAngle)")
        let size = result.image.sizeInMillimeters
        #expect(abs(size.width - 85.6) < 1.2, "width \(size.width)")
        #expect(abs(size.height - 53.98) < 1.2, "height \(size.height)")
    }

    @Test(arguments: [-12.0, 0.0, 4.4, 33.0])
    func inkRectangleFindsTiltAndSizeWithoutVision(degrees: Double) throws {
        let scan = tiltedCardScan(degrees: degrees)
        let quad = try #require(Deskew.inkQuad(in: scan))
        #expect(abs(abs(quad.angle) - abs(degrees)) < 0.5, "angle \(quad.angle)")
        #expect(abs(quad.topLength / 300 * 25.4 - 85.6) < 0.8)
        #expect(abs(quad.sideLength / 300 * 25.4 - 53.98) < 0.8)
        #expect(quad.isRectangular)
    }

    @Test func skewedOutlineIsNotTrusted() {
        let trapezoid = Deskew.Quad(
            topLeft: CGPoint(x: 0, y: 600), topRight: CGPoint(x: 1000, y: 680),
            bottomLeft: CGPoint(x: 0, y: 0), bottomRight: CGPoint(x: 1000, y: 0)
        )
        #expect(!trapezoid.isRectangular)
    }

    @Test(arguments: [0.0, 180.0, 175.0, -170.0])
    func upsideDownCardIsTurnedByItsText(degrees: Double) {
        let scan = tiltedCardScan(degrees: degrees, text: "BUNDESREPUBLIK\nDEUTSCHLAND\nMUSTERMANN Erika")
        let result = Deskew.extractCard(from: scan)
        #expect(result.quarterTurns == (abs(degrees) > 90 ? 2 : 0))
        #expect(result.image.pixelSize.width > result.image.pixelSize.height, "stays landscape")
    }

    @Test func blankCardIsNeverTurned() {
        #expect(Deskew.extractCard(from: tiltedCardScan(degrees: 180)).quarterTurns == 0)
    }

    /// A card put on the glass a quarter turn round comes back landscape and reading normally; a card printed
    /// upright (portrait) comes back landscape too, lying on its side.
    @Test(arguments: [(900, 560), (560, 900)])
    func quarterTurnedCardIsTurnedBack(width: Int, height: Int) throws {
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 34, nil)
        for (index, line) in ["IDENTITY CARD", "Surname Example", "Given names Sample", "Valid until 01.01.2035"].enumerated() {
            let text = NSAttributedString(string: line, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1)
            ])
            context.textPosition = CGPoint(x: 30, y: height - 80 - index * 60)
            CTLineDraw(CTLineCreateWithAttributedString(text), context)
        }
        let drawn = try #require(context.makeImage())
        let upright = ScanImage(cgImage: drawn, dpi: 300)
        let turned = try #require(upright.rotatedClockwise())
        let result = TextOrientation.upright(turned)
        #expect(result.image.pixelSize.width > result.image.pixelSize.height)
        if width > height {
            #expect(result.quarterTurns == 3)
            #expect(result.image.pixelSize == upright.pixelSize)
        }
    }

    @Test func wordScoreSeparatesWordsFromUpsideDownJunk() {
        #expect(TextOrientation.wordScore(["BUNDESREPUBLIK", "Stadt Musterort", "01.01.40"]) == 14 + 5 + 9 + 8)
        #expect(TextOrientation.wordScore(["AM", "C1E", "29.02.26", "10."]) == 8 + 2)
        // Sideways text: two-letter scraps, nothing a word.
        #expect(TextOrientation.wordScore(["> Lll Ln", "iJ w rn", "LU", "Q Ln <"]) == 3)
        #expect(TextOrientation.wordScore(["V)Ilk13 NNVVUE131sn", "aNVIHasin3a", "Iisnd31JS3aNns", "9Z'Z0'6Z"]) == 0)
    }

    @Test(arguments: [0.0, 6.0, -19.4])
    func straightenedCardHasNoDarkBorder(degrees: Double) throws {
        let image = Deskew.extractCard(from: tiltedCardScan(degrees: degrees)).image
        let width = image.cgImage.width, height = image.cgImage.height
        // The margin left around the card is transparent; just inside it, 4 px strips along each edge show the card.
        // A few pixels past the margin, since the lid is cleared up to where the card really starts.
        let ring = Int(ScanTuning.cardMarginMillimetres * image.dpi / 25.4) + 6
        let strips = [
            CGRect(x: ring, y: 40, width: 4, height: height - 80), CGRect(x: width - ring - 4, y: 40, width: 4, height: height - 80),
            CGRect(x: 40, y: ring, width: width - 80, height: 4), CGRect(x: 40, y: height - ring - 4, width: width - 80, height: 4)
        ]
        for edge in strips {
            let strip = try #require(image.cropped(to: edge))
            // The synthetic card body is mid-grey, so this catches black or transparent pixels and shadows, not the card.
            #expect(averageBrightness(strip) > 0.50, "edge \(edge) must be card, not black background")
        }
        // The lid around the card is not shown.
        #expect(alpha(image.cgImage, x: width / 2, y: 0) == 0)
        #expect(alpha(image.cgImage, x: 0, y: 0) == 0)
        #expect(alpha(image.cgImage, x: width / 2, y: height / 2) == 255)
    }

    @Test(arguments: [0.0, 22.8, -35.0])
    func dustAroundTheCardChangesNeitherAngleNorSize(degrees: Double) {
        let scan = tiltedCardScan(degrees: degrees, specks: true)
        let tight = Deskew.extractCard(from: scan, margin: 0, fixUpsideDown: false)
        #expect(abs(abs(tight.correctedAngle) - abs(degrees)) < 0.5, "angle \(tight.correctedAngle)")
        #expect(abs(tight.image.sizeInMillimeters.width - 85.6) < 1.2, "width \(tight.image.sizeInMillimeters.width)")
        #expect(abs(tight.image.sizeInMillimeters.height - 53.98) < 1.2, "height \(tight.image.sizeInMillimeters.height)")
    }

    @Test func otherSideSizeIsUsedAndChecked() throws {
        let scan = tiltedCardScan(degrees: 18, specks: true)
        let matching = Deskew.extractCard(from: scan, fixUpsideDown: false, expectedSize: CGSize(width: 85.6, height: 53.98))
        let size = try #require(matching.cardSize)
        #expect(abs(size.width - 85.6) < 1.2 && abs(size.height - 53.98) < 1.2)
        #expect(!matching.sizeMismatch)
        // A passport-sized "other side" cannot be this card: flag it instead of forcing a wrong crop.
        let passport = Deskew.extractCard(from: scan, fixUpsideDown: false, expectedSize: CGSize(width: 125, height: 88))
        #expect(passport.sizeMismatch)
    }

    @Test func nearlyWhiteCardIsFoundByItsEdgeShadow() {
        // Body as bright as the lid; only the thin shadow along the card edge and the print stand out.
        let scan = tiltedCardScan(degrees: 8, text: "BUNDESREPUBLIK", body: CGColor(gray: 0.985, alpha: 1))
        let context = ScanImage.makeContext(width: scan.cgImage.width, height: scan.cgImage.height)!
        context.draw(scan.cgImage, in: CGRect(x: 0, y: 0, width: scan.cgImage.width, height: scan.cgImage.height))
        context.translateBy(x: Double(scan.cgImage.width) / 2, y: Double(scan.cgImage.height) / 2)
        context.rotate(by: 8 * .pi / 180)
        let card = CGSize(width: 85.6 / 25.4 * 300, height: 53.98 / 25.4 * 300), radius = 3.18 / 25.4 * 300
        context.setStrokeColor(gray: 0.6, alpha: 1)
        context.setLineWidth(4)
        context.addPath(CGPath(
            roundedRect: CGRect(x: -card.width / 2, y: -card.height / 2, width: card.width, height: card.height),
            cornerWidth: radius, cornerHeight: radius, transform: nil
        ))
        context.strokePath()
        let result = Deskew.extractCard(from: ScanImage(cgImage: context.makeImage()!, dpi: 300), margin: 0, fixUpsideDown: false)
        #expect(abs(abs(result.correctedAngle) - 8) < 1)
        #expect(abs(result.image.sizeInMillimeters.width - 85.6) < 1.5)
        #expect(abs(result.image.sizeInMillimeters.height - 53.98) < 1.5)
    }

    @Test func passportPageIsNotForcedIntoCardShape() {
        let result = Deskew.extractCard(
            from: tiltedCardScan(degrees: 12, size: CGSize(width: 125, height: 88)), margin: 0, fixUpsideDown: false
        )
        #expect(abs(result.image.sizeInMillimeters.width - 125) < 1.5)
        #expect(abs(result.image.sizeInMillimeters.height - 88) < 1.5)
    }

    @Test func emptyGlassFindsNoCard() {
        let context = ScanImage.makeContext(width: 1200, height: 900)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        let result = Deskew.extractCard(from: ScanImage(cgImage: context.makeImage()!, dpi: 300))
        #expect(!result.foundEdges)
    }

    /// The card keeps the size it was measured at: the cut is the card plus the small margin on each side,
    /// never fitted to a standard card size.
    @Test(arguments: [0.0, 5.0])
    func cardIsCutAtItsMeasuredSize(degrees: Double) {
        let result = Deskew.extractCard(from: tiltedCardScan(degrees: degrees))
        let size = result.image.sizeInMillimeters
        let margin = 2 * ScanTuning.cardMarginMillimetres
        #expect(abs(size.width - (85.6 + margin)) < 0.5, "width \(size.width)")
        #expect(abs(size.height - (53.98 + margin)) < 0.5, "height \(size.height)")
    }

    @Test func straightCardIsCroppedTightly() {
        let result = Deskew.extractCard(from: tiltedCardScan(degrees: 0), margin: 0)
        let size = result.image.sizeInMillimeters
        #expect(abs(size.width - 85.6) < 0.8)
        #expect(abs(size.height - 53.98) < 0.8)
    }
}

@Suite("Document templates")
struct DocumentTemplateTests {
    @Test(arguments: [
        ("DE", "Personalausweis_Reisepass_Fuehrerschein_Aufenthaltstitel_Gesundheitskarte_Schwerbehindertenausweis"),
        ("AT", "Personalausweis_Reisepass_Fuehrerschein_Aufenthaltstitel_e-card_Behindertenpass"),
        ("CH", "Identitaetskarte_Pass_Fuehrerausweis_Auslaenderausweis_Versichertenkarte"),
        ("TR", "Kimlik-Karti_Pasaport_Ehliyet_Ikamet-Izni"),
        ("FR", "Carte-d-identite_Passeport_Permis-de-conduire_Titre-de-sejour_Carte-Vitale"),
        ("ES", "DNI_Pasaporte_Permiso-de-conducir_TIE_Tarjeta-sanitaria"),
        ("IT", "Carta-d-identita_Passaporto_Patente_Permesso-di-soggiorno_Tessera-sanitaria"),
        ("NL", "Identiteitskaart_Paspoort_Rijbewijs_Verblijfsdocument_Zorgpas"),
        ("PL", "Dowod-osobisty_Paszport_Prawo-jazdy_Karta-pobytu_Karta-EKUZ"),
        ("GB", "ID-Card_Passport_Driving-Licence_Residence-Permit_Health-Card"),
        ("US", "ID-Card_Passport_Driver-s-License_Residence-Permit_Health-Card"),
        ("BR", "ID-Card_Passport_Driver-s-License_Residence-Permit_Health-Card")
    ])
    func builtInSetPerCountry(region: String, fileName: String) {
        let set = DocumentTemplate.builtIn(for: region)
        #expect(ASCIIName.fileName(for: set.map(\.name)) == fileName)
        #expect(set.allSatisfy { $0.name.unicodeScalars.allSatisfy(\.isASCII) })
        #expect(set.allSatisfy { $0.hasBack == ($0.kind != .passport) })
        #expect(set.first { $0.kind == .passport }?.hasBack == false)
    }

    @Test func templatesSavedWithoutKindStillDecode() throws {
        let saved = Data(#"[{"name":"Blauer Ausweis","hasBack":false}]"#.utf8)
        let decoded = try JSONDecoder().decode([DocumentTemplate].self, from: saved)
        #expect(decoded == [DocumentTemplate(name: "Blauer Ausweis", hasBack: false)])
        #expect(decoded.first?.kind == nil)
    }

    @Test func otherLettersFoldToASCII() {
        #expect(ASCIIName.from("Legitymacja szkolna \u{141}\u{F3}d\u{17A}") == "Legitymacja szkolna Lodz")
        #expect(ASCIIName.from("Carte \u{153}uvre \u{E6} \u{F8}") == "Carte oeuvre ae o")
        #expect(ASCIIName.from("Tarjeta de residencia \u{F1}") == "Tarjeta de residencia n")
    }

    // The German umlauts and sharp s below are intentional test data for the ASCII folding.
    @Test func userTemplatesAreStoredInASCII() throws {
        let template = DocumentTemplate(name: "  Führungszeugnis ", hasBack: false)
        #expect(template.name == "Fuehrungszeugnis")
        let decoded = try JSONDecoder().decode(DocumentTemplate.self, from: JSONEncoder().encode(template))
        #expect(decoded == template)
    }

    @Test func asciiNamesForFiles() {
        #expect(ASCIIName.from("Führerschein") == "Fuehrerschein")
        #expect(ASCIIName.from("Straße Größe") == "Strasse Groesse")
        #expect(ASCIIName.fileName(for: ["Personalausweis", "Führerschein", "Blauer Ausweis"])
            == "Personalausweis_Fuehrerschein_Blauer-Ausweis")
        #expect(ASCIIName.fileName(for: []) == "Documents")
    }

    @Test func turkishNamesFoldSimply() {
        #expect(ASCIIName.from("S\u{FC}r\u{FC}c\u{FC} Belgesi") == "Surucu Belgesi")
        #expect(ASCIIName.from("\u{C7}al\u{131}\u{15F}ma \u{130}zni \u{131}\u{11F}") == "Calisma Izni ig")
        #expect(ASCIIName.from("\u{D6}\u{11F}renci Kart\u{131}") == "Ogrenci Karti")
    }
}
