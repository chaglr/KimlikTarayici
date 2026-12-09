import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: resolution, colour and scan mode are kept per kind of page, so one kind never changes another's.
// Module: KimlikTarayici, OutputSettings.use(_:). Existing tests: none.
// Instruction: scan settings follow the page kind.

@MainActor
@Test func eachKindOfPageKeepsItsOwnScanSettings() throws {
    let suite = "ScanGroupTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = OutputSettings(defaults: defaults)

    #expect(settings.dpi == 300 && settings.color == .color && settings.scanIntent == .automatic)
    settings.use(.photos)
    #expect(settings.dpi == 600 && settings.color == .color && settings.scanIntent == .photo)
    settings.use(.documents)
    #expect(settings.dpi == 300 && settings.color == .gray && settings.scanIntent == .documentPage)

    settings.dpi = 200
    settings.use(.multi)
    #expect(settings.dpi == 300 && settings.color == .color)
    settings.use(.documents)
    #expect(settings.dpi == 200)

    #expect(OutputSettings(defaults: defaults).dpi == 300)
}

@MainActor
@Test func scannerResolutionChangesPreserveSavedPreferences() throws {
    let suite = "ScanGroupTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    defaults.set(300, forKey: "dpi")
    defaults.set(600, forKey: "dpi.photos")
    let settings = OutputSettings(defaults: defaults)

    settings.use(.multi)
    settings.adopt(resolutions: [1200])
    #expect(settings.dpi == 1200)
    #expect(defaults.integer(forKey: "dpi") == 300)
    settings.adopt(resolutions: [75, 300, 600, 1200])
    #expect(settings.dpi == 300)

    settings.use(.photos)
    settings.adopt(resolutions: [300])
    #expect(settings.dpi == 300)
    #expect(defaults.integer(forKey: "dpi.photos") == 600)
    settings.use(.multi)
    settings.adopt(resolutions: [300, 600, 1200])
    #expect(settings.dpi == 300)

    let relaunched = OutputSettings(defaults: defaults)
    relaunched.adopt(resolutions: [])
    #expect(relaunched.dpi == 300)
    relaunched.use(.photos)
    relaunched.adopt(resolutions: [300, 600, 1200])
    #expect(relaunched.dpi == 600)
}

/// Filling the page is chosen per kind of page: an enlarged photo never makes the next ID copy other than real size.
@MainActor
@Test func fillThePageIsKeptPerKindOfPage() throws {
    let suite = "ScanGroupTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let settings = OutputSettings(defaults: defaults)

    settings.use(.photos)
    settings.fillsPage = true
    settings.use(.multi)
    #expect(!settings.fillsPage)
    settings.use(.photos)
    #expect(settings.fillsPage)
}
