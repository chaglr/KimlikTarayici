import CoreML
import Foundation
import Testing
import Vision
@testable import BeamScanCore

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

    /// The Neural Engine's model compiler froze the processing of backs; text recognition stays on the CPU.
    @Test func textRequestsRunOnTheCPU() throws {
        let device = try #require(VNRecognizeTextRequest.onCPU().computeDevice(for: .main))
        guard case .cpu = device else { Issue.record("Expected the CPU, got \(device)"); return }
    }

    @Test func td3() {
        let result = MRZParser.parse(passport)
        #expect(result?.info.hasBack == false)
        #expect(result?.info.documentType != nil)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func td1() {
        let result = MRZParser.parse(identity)
        #expect(result?.info.hasBack == nil)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func germanSingleLetterCodeBecomesThreeLetters() {
        let german = [identity[0].replacingOccurrences(of: "I<UTO", with: "I<D<<"), identity[1], identity[2]]
        #expect(MRZParser.parse(german)?.info.country == "DEU")
    }

    @Test func td1WithExtendedDocumentNumber() {
        let lines = [
            "I<UTOD23145890<7349<<<<<<<<<<<",
            "7408122F1204159UTO<<<<<<<<<<<6",
            "ERIKSSON<<ANNA<MARIA<<<<<<<<<<"
        ]
        #expect(MRZParser.parse(lines) != nil)
        var broken = lines
        broken[0] = "I<UTOD23145890<7348<<<<<<<<<<<"
        #expect(MRZParser.parse(broken) == nil)
    }

    @Test func td2() {
        let lines = ["I<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<", "D231458907UTO7408122F1204159<<<<<<<6"]
        let result = MRZParser.parse(lines)
        #expect(result?.info.hasBack == nil)
        #expect(result?.info.country == "UTO")
        #expect(result?.expiry == "120415")
    }

    @Test func td2WithExtendedDocumentNumber() {
        let lines = ["I<UTOERIKSSON<<ANNA<MARIA<<<<<<<<<<<", "D23145890<UTO7408122F12041597349<<<2"]
        #expect(MRZParser.parse(lines) != nil)
        #expect(MRZParser.parse([lines[0], "D23145890<UTO7408122F12041597349<<<3"]) == nil)
    }

    @Test func modelNamesAnMRZCard() async {
        let info = await DocumentRecognition.recognize(identity + ["Aufenthaltstitel"], classifier: { _ in
            CardInfo(documentType: "Aufenthaltstitel")
        })
        #expect(info?.documentType == "Aufenthaltstitel")
        #expect(info?.country == "UTO")
        #expect(info?.expiry == DocumentExpiry.parse("120415"))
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
        #expect(MRZParser.parse(noisyID) != nil)
        let noisyCountry = passport.map { $0.replacingOccurrences(of: "UTO", with: "UT0") }
        #expect(MRZParser.parse(noisyCountry)?.info.country == "UTO")
    }

    @Test func fileNameIsDateThenType() {
        let date = Date(timeIntervalSince1970: 1791547200)
        let licence = CardInfo(documentType: "F\u{FC}hrerschein", country: "DE")
        #expect(licence.fileName(scanDate: date) == "2026-10-09_Fuehrerschein")
        #expect(CardInfo().fileName(scanDate: date) == "2026-10-09")
    }
}
