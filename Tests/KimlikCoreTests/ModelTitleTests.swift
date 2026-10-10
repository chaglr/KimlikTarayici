import KimlikCore
import Testing

struct ModelTitleTests {
    @Test func knownTitleIsKept() {
        #expect(DocumentRecognition.modelTitle("Reisepass") == "Reisepass")
        #expect(DocumentRecognition.modelTitle("  reisepass ") == "Reisepass")
    }

    @Test func unknownTitleFromTheModelIsKept() {
        #expect(DocumentRecognition.modelTitle("Impfbuch") == "Impfbuch")
        #expect(DocumentRecognition.modelTitle("Internationale Bescheinigungen") == "Internationale Bescheinigungen")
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
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 61)) == nil)
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 60))?.count == 60)
    }
}
