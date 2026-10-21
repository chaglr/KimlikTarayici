import Testing
@testable import KimlikTarayici

// Behaviour: a page's file base name stays within the length a file system accepts (CardDeck.limitedFileBaseName).
// Module: KimlikTarayici, CardDeck. Existing tests: CardNameTests.swift (a deck helper), not for file names.
// Instruction: "devam et".

@Test func longPageNamesAreCutToTheLimit() {
    let long = String(repeating: "Personalausweis_", count: 40)
    #expect(CardDeck.limitedFileBaseName(long).count == CardDeck.maxFileBaseLength)
    #expect(CardDeck.limitedFileBaseName("Reisepass_DE_2026-10-21") == "Reisepass_DE_2026-10-21")
}
