import KimlikCore
import Testing

struct ModelTitleTests {
    @Test func titleIsTrimmed() {
        #expect(DocumentRecognition.modelTitle("  Reisepass ") == "Reisepass")
    }

    @Test func anyTitleFromTheModelIsKept() {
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
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 41)) == nil)
        #expect(DocumentRecognition.modelTitle(String(repeating: "A", count: 40))?.count == 40)
        #expect(DocumentRecognition.modelTitle("One two three four five six") == nil)
    }
}
