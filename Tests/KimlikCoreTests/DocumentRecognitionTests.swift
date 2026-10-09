import Foundation
import Testing
@testable import KimlikCore

struct DocumentRecognitionTests {
    private let passport = [
        "P<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<<<<<<<<<",
        "L898902C36UTO7408122F1204159ZE184226B<<<<<10"
    ]
    private let identity = [
        "I<UTOD231458907<<<<<<<<<<<<<<<",
        "7408122F1204159UTO<<<<<<<<<<<6",
        "ERIKSSON<<ANNA<MARIA<<<<<<<<<<"
    ]

    @Test func td3() {
        let result = MRZParser.parse(passport)
        #expect(result?.info.docType == .passport)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func td1() {
        let result = MRZParser.parse(identity)
        #expect(result?.info.docType == .idCard)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func td1WithExtendedDocumentNumber() {
        let lines = [
            "I<UTOD23145890<7349<<<<<<<<<<<",
            "7408122F1204159UTO<<<<<<<<<<<6",
            "ERIKSSON<<ANNA<MARIA<<<<<<<<<<"
        ]
        #expect(MRZParser.parse(lines)?.info.docType == .idCard)
        var broken = lines
        broken[0] = "I<UTOD23145890<7348<<<<<<<<<<<"
        #expect(MRZParser.parse(broken) == nil)
    }

    @Test func td2() {
        let lines = ["I<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<", "D231458907UTO7408122F1204159<<<<<<<6"]
        let result = MRZParser.parse(lines)
        #expect(result?.info.docType == .idCard)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func td2WithExtendedDocumentNumber() {
        let lines = ["I<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<", "D23145890<UTO7408122F12041597349<<<2"]
        #expect(MRZParser.parse(lines)?.info.docType == .idCard)
        #expect(MRZParser.parse([lines[0], "D23145890<UTO7408122F12041597349<<<3"]) == nil)
    }

    @Test func mrzWithPrintedTitle() async {
        let info = await DocumentRecognition.recognize(identity + ["Aufenthaltstitel"])
        #expect(info?.docType == .residencePermit)
        #expect(info?.country == "UTO")
        #expect(info?.localName == "Aufenthaltstitel")
    }

    @Test func digitsAndGarbage() {
        #expect(MRZParser.checkDigit("L898902C3") == 6)
        #expect(MRZParser.checkDigit("740812") == 2)
        #expect(MRZParser.checkDigit("!") == nil)
        #expect(MRZParser.parse(["hello", "<<<"]) == nil)
        var invalid = passport
        invalid[1].replaceSubrange(invalid[1].startIndex...invalid[1].startIndex, with: "M")
        #expect(MRZParser.parse(invalid) == nil)
        var invalidID = identity
        invalidID[1] = String(invalidID[1].dropLast()) + "5"
        #expect(MRZParser.parse(invalidID) == nil)
        #expect(MRZParser.parse([String(repeating: "<", count: 10000)]) == nil)
    }

    @Test func noise() {
        var noisy = passport
        noisy[0] = noisy[0].replacingOccurrences(of: "<", with: "< ")
        noisy[1] = noisy[1].replacingOccurrences(of: "120415", with: "12O415")
        #expect(MRZParser.parse(noisy)?.expiry == "120415")
        let noisyID = identity.map { $0.replacingOccurrences(of: "D23145890", with: "D2314589O") }
        #expect(MRZParser.parse(noisyID)?.info.docType == .idCard)
        let noisyCountry = passport.map { $0.replacingOccurrences(of: "UTO", with: "UT0") }
        #expect(MRZParser.parse(noisyCountry)?.info.country == "UTO")
    }

    @Test func mappingAndName() {
        #expect(DocumentType.mrzCode("P") == .passport)
        for code: Character in ["I", "A", "C"] { #expect(DocumentType.mrzCode(code) == .idCard) }
        #expect(DocumentType.mrzCode("X") == nil)
        let date = Date(timeIntervalSince1970: 1791547200)
        let info = CardInfo(docType: .idCard, country: "DE")
        #expect(info.fileName(scanDate: date) == "Personalausweis_DE_2026-10-09")
        let licence = CardInfo(docType: .drivingLicence, localName: "F\u{FC}hrerschein")
        #expect(licence.fileName(scanDate: date) == "Fuehrerschein_2026-10-09")
        #expect(DocumentRecognition.heuristic(["Passport"])?.docType == .passport)
        #expect(DocumentRecognition.heuristic(["ERIKSSON ANNA"]) == nil)
    }
}
