import Testing
@testable import KimlikCore

struct KnownDocumentsTests {
    @Test func misreadTitlesStillMatch() {
        // Read this way from a real driving licence on the HP OfficeJet 5200.
        #expect(KnownDocuments.match(["F\u{DC}RBERSCHEIN BUNDESREPUBUK DEUTSCHLAND"]) == "F\u{FC}hrerschein")
        #expect(KnownDocuments.match(["T\u{DC}RK\u{130}YE CUMHUR\u{130}YET\u{130} K\u{130}ML\u{130}K KARTI"]) == "Kimlik Kart\u{131}")
        #expect(KnownDocuments.match(["Schwerbehinderterausweis"]) == "Schwerbehindertenausweis")
    }

    @Test func nationalTitleWinsOverTheEnglishOne() {
        #expect(KnownDocuments.match(["REISEPASS", "PASSPORT - PASSEPORT"]) == "Reisepass")
        #expect(KnownDocuments.match(["KINDERREISEPASS"]) == "Kinderreisepass")
    }

    @Test func otherCardsAreLeftToTheModel() {
        #expect(KnownDocuments.match(["Sparkasse", "Maestro"]) == nil)
        #expect(KnownDocuments.match(["DEMO ID CARD", "ALEX SAMPLE"]) == nil)
        #expect(KnownDocuments.match(["PASSAGE"]) == nil)
    }

    @Test func paymentCardsAreNamedByBankAndBrand() {
        #expect(KnownDocuments.paymentCard(["Sparkasse K\u{F6}lnBonn", "IBAN DE00 0000", "girocard", "Maestro"]) == "Sparkasse girocard")
        #expect(KnownDocuments.paymentCard(["Deutsche Bank", "IBAN", "Maestro"]) == "Deutsche Bank Maestro")
        #expect(KnownDocuments.paymentCard(["N26", "Mastercard"]) == "N26 Mastercard")
        #expect(KnownDocuments.paymentCard(["Gesundheitskarte", "AOK"]) == nil)
    }

    @Test func distanceCountsEdits() {
        #expect(KnownDocuments.distance("fuhrerschein", "furberschein") == 2)
        #expect(KnownDocuments.distance("", "abc") == 3)
    }
}
