import BeamScanCore
import Testing

struct ModelTitleTests {
    @Test func titleIsTrimmed() {
        #expect(DocumentRecognition.modelTitle("  Reisepass ") == "Reisepass")
    }

    @Test func anyTitleFromTheModelIsKept() {
        #expect(DocumentRecognition.modelTitle("Impfbuch") == "Impfbuch")
        #expect(DocumentRecognition.modelTitle("Internationale Bescheinigungen") == "Internationale Bescheinigungen")
    }

    @Test func titleMustBePrintedOnTheCard() {
        let card = "BUNDESREPUBLIK DEUTSCHLAND\nF\u{DC}HRER-SCHEIN\nMustermann"
        #expect(DocumentRecognition.modelTitle("F\u{FC}hrerschein", printedIn: card) == "F\u{FC}hrerschein")
        // A card with no title got an invented one before this check.
        #expect(DocumentRecognition.modelTitle("Personalausweis", printedIn: card) == nil)
    }

    @Test func bankNameAndBrandMayStandOnDifferentLines() {
        let card = "Sparkasse\nDebitkarte\nMaestro"
        #expect(DocumentRecognition.modelTitle("Sparkasse Maestro", printedIn: card) == "Sparkasse Maestro")
        #expect(DocumentRecognition.modelTitle("Deutsche Bank Maestro", printedIn: card) == nil)
    }

    @Test func missingOrBlankTitleIsNil() {
        #expect(DocumentRecognition.modelTitle(nil) == nil)
        #expect(DocumentRecognition.modelTitle("   ") == nil)
    }

    @Test func titleWithDigitsOrMRZFillerIsRejected() {
        #expect(DocumentRecognition.modelTitle("Ausweis 2026") == nil)
        #expect(DocumentRecognition.modelTitle("IDD<<ERIKSSON") == nil)
    }

    @Test func overlongTitleIsRejected() {
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 41)) == nil)
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 40))?.count == 40)
        #expect(DocumentRecognition.modelTitle("One two three four five six") == nil)
    }
}
