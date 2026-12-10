import Testing
@testable import BeamScanCore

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

    @Test func otherCountriesTitlesMatch() {
        #expect(KnownDocuments.match(["CARTE NATIONALE D'IDENTIT\u{C9}", "IDENTITY CARD"]) == "Carte nationale d'identit\u{E9}")
        #expect(KnownDocuments.match(["DOWOD OSOBISTY", "RZECZPOSPOLITA POLSKA"]) == "Dow\u{F3}d osobisty")
        #expect(KnownDocuments.match(["PRAWO JAZDY"]) == "Prawo jazdy")
        #expect(KnownDocuments.match(["PASSAPORTO", "PASSPORT", "PASSEPORT"]) == "Passaporto")
        #expect(KnownDocuments.match(["DRIVER LICENSE", "CALIFORNIA"]) == "Driver License")
    }

    @Test func aMisreadNeverTakesAnotherExactTitle() {
        #expect(KnownDocuments.match(["PASAPORTE", "PASSPORT"]) == "Pasaporte")
        #expect(KnownDocuments.match(["PASAPORT", "PASSPORT"]) == "Pasaport")
        #expect(KnownDocuments.match(["PASZPORT"]) == "Paszport")
    }

    @Test func theTitlePrintedFirstWins() {
        #expect(KnownDocuments.match(["PASSPORT PASSEPORT PASAPORTE", "UNITED STATES OF AMERICA"]) == "Passport")
        #expect(KnownDocuments.match(["PASSPORT", "PASSEPORT"]) == "Passport")
        #expect(KnownDocuments.match(["PASAPORTE PASSPORT PASSEPORT"]) == "Pasaporte")
        #expect(KnownDocuments.match(["PERSONALAUSWEIS IDENTITY CARD CARTE D'IDENTIT\u{C9}"]) == "Personalausweis")
    }

    @Test func otherCountriesBanksMatch() {
        #expect(KnownDocuments.paymentCard(["BNP PARIBAS", "VISA"]) == "BNP Paribas Visa")
        #expect(KnownDocuments.paymentCard(["mBank", "Mastercard"]) == "mBank Mastercard")
        #expect(KnownDocuments.paymentCard(["Intesa Sanpaolo", "Bancomat"]) == "Intesa Sanpaolo Bancomat")
        #expect(KnownDocuments.paymentCard(["Rabobank", "V PAY"]) == "Rabobank V PAY")
        #expect(KnownDocuments.paymentCard(["Bank of America", "VISA"]) == "Bank of America Visa")
    }

    @Test func everyCountryKeepsItsOwnList() {
        #expect(KnownDocuments.titlesByCountry.map(\.key) == ["DE", "TR", "ES", "IT", "NL", "PL", "FR", "GB/US"])
        #expect(KnownDocuments.banksByCountry.allSatisfy { !$0.value.isEmpty })
    }

    @Test func distanceCountsEdits() {
        #expect(KnownDocuments.distance("fuhrerschein", "furberschein") == 2)
        #expect(KnownDocuments.distance("", "abc") == 3)
    }
}
