import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func aTypeRenamedAtSaveNamesTheNextCardOfThatKind() throws {
    let suite = "LearnedTypeTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = IntelligenceSettings(defaults: defaults)
    var card = CardEntry()
    card.recognition[.front] = CardInfo(documentType: "TURKIYE CUMHURIYETI KIMLIK KARTI")

    settings.learn(savedType: " Kimlik ", for: [card])
    #expect(settings.named(CardInfo(documentType: "Turkiye Cumhuriyeti Kimlik Karti"))?.documentType == "Kimlik")

    // Renamed again from the learned name: the original type follows.
    card.recognition[.front] = settings.named(card.recognition[.front])
    settings.learn(savedType: "TC Kimlik", for: [card])
    #expect(settings.named(CardInfo(documentType: "TURKIYE CUMHURIYETI KIMLIK KARTI"))?.documentType == "TC Kimlik")
    // Stored, so a new launch knows it too.
    #expect(IntelligenceSettings(defaults: defaults).named(CardInfo(documentType: "Kimlik"))?.documentType == "TC Kimlik")
}

@MainActor
@Test func nothingIsLearnedFromAPageWithSeveralTypes() throws {
    let suite = "LearnedTypeTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = IntelligenceSettings(defaults: defaults)
    var first = CardEntry(), second = CardEntry()
    first.recognition[.front] = CardInfo(documentType: "Reisepass")
    second.recognition[.front] = CardInfo(documentType: "Gesundheitskarte")

    settings.learn(savedType: "Papiere", for: [first, second])
    #expect(settings.named(CardInfo(documentType: "Reisepass"))?.documentType == "Reisepass")
}
