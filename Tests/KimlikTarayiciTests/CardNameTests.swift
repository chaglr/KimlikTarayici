import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func typedNameBecomesTheCardNameAndStopsThePrompt() throws {
    let deck = try makeDeck()
    let card = CardEntry()
    deck.cards = [card]
    #expect(card.needsName)

    deck.setName("Impfbuch", for: card.id)

    let updated = try #require(deck.cards.first)
    #expect(updated.cardInfo?.localName == "Impfbuch")
    #expect(updated.needsName == false)
    #expect(updated.suggestedFileName?.contains("Impfbuch") == true)
}

@MainActor
@Test func blankNameIsIgnored() throws {
    let deck = try makeDeck()
    let card = CardEntry()
    deck.cards = [card]

    deck.setName("   \n", for: card.id)

    #expect(deck.cards.first?.cardInfo == nil)
    #expect(deck.cards.first?.needsName == true)
}

@MainActor
@Test func nameKeepsTheRecognisedTypeAndCountry() throws {
    let deck = try makeDeck()
    var card = CardEntry()
    card.recognition[.front] = CardInfo(docType: .passport, country: "DEU")
    deck.cards = [card]

    deck.setName("Reisepass Test", for: card.id)

    let info = try #require(deck.cards.first?.cardInfo)
    #expect(info.docType == .passport)
    #expect(info.country == "DEU")
    #expect(info.localName == "Reisepass Test")
}

@MainActor
@Test func unknownCardIdChangesNothing() throws {
    let deck = try makeDeck()
    let card = CardEntry()
    deck.cards = [card]

    deck.setName("Irgendwas", for: UUID())

    #expect(deck.cards.first?.cardInfo == nil)
}

@Test func chosenTemplateSkipsTheNamePrompt() {
    let card = CardEntry(template: DocumentTemplate(name: "Reisepass"))
    #expect(card.needsName == false)
}

@MainActor
private func makeDeck() throws -> CardDeck {
    let suite = "CardNameTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    return CardDeck(board: StatusBoard(), settings: OutputSettings(defaults: defaults))
}
