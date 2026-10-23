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
