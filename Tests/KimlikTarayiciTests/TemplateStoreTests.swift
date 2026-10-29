import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
struct TemplateStoreTests {
    private func freshDefaults() -> UserDefaults {
        let name = "TemplateStoreTests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func countryDefaultsToTheLocaleRegion() {
        let store = TemplateStore(defaults: freshDefaults(), locale: Locale(identifier: "fr_FR"))
        #expect(store.country == "FR")
        #expect(store.builtIn.first?.name == "Carte d'identite")
    }

    @Test func unsupportedRegionGetsTheGenericSet() {
        let store = TemplateStore(defaults: freshDefaults(), locale: Locale(identifier: "pt_BR"))
        #expect(store.country == "")
        #expect(store.builtIn.map(\.name).contains("Passport"))
    }

    @Test func chosenCountryPersistsAndKeepsCustomTemplates() {
        let defaults = freshDefaults()
        let store = TemplateStore(defaults: defaults, locale: Locale(identifier: "en_US"))
        store.add(name: "Library Card", hasBack: false)
        store.country = "NL"
        let reopened = TemplateStore(defaults: defaults, locale: Locale(identifier: "en_US"))
        #expect(reopened.country == "NL")
        #expect(reopened.all.first?.name == "Identiteitskaart")
        #expect(reopened.all.last?.name == "Library Card")
    }
}
