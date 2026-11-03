import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: choosing "Demo Scanner" in the device picker connects to the built-in sample scanner without any
// network lookup, and is never remembered as a real scanner's address.
// Module: KimlikTarayici, ScannerConnection with ScannerConnection.demoScannerID. Existing tests: DiscoveryTests (no demo).
// Instruction: plan and build a demo mode for App Review.

@MainActor
@Test func demoScannerConnectsWithoutTheNetwork() async throws {
    let suite = "DemoConnectionTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let connection = ScannerConnection(defaults: defaults)

    connection.selectedScannerID = ScannerConnection.demoScannerID
    #expect(connection.isDemo)
    #expect(connection.offlineScannerID == nil)
    #expect(try await connection.baseURL() == DemoScanner.baseURL)

    await connection.refreshCapabilities()
    // The demo offers 75 to 600 dpi; the app leaves out what is below 100.
    #expect(connection.resolutions == [100, 150, 200, 300, 600])
    #expect(defaults.string(for: .lastScannerURL) == nil)
    #expect(defaults.string(for: .scanner) == ScannerConnection.demoScannerID)
}

/// "Try the Demo Scanner" shows only once the search has run a while, found nothing, and nothing else was chosen.
@MainActor
@Test func demoScannerIsOfferedOnlyAfterALongEmptySearch() throws {
    let suite = "DemoConnectionTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let connection = ScannerConnection(defaults: defaults)

    #expect(!connection.offersDemoScanner)
    connection.hasSearchedLong = true
    #expect(connection.offersDemoScanner)
    connection.selectedScannerID = ScannerConnection.manualScannerID
    #expect(!connection.offersDemoScanner)
    connection.selectedScannerID = ScannerConnection.demoScannerID
    #expect(!connection.offersDemoScanner)
}

/// The demo has only glass, so Documents stops offering the feeder once its capabilities are read, not before.
@MainActor
@Test func demoScannerOffersNoFeeder() async throws {
    let suite = "DemoConnectionTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let connection = ScannerConnection(defaults: defaults)

    connection.selectedScannerID = ScannerConnection.demoScannerID
    #expect(connection.canScanFeeder)
    await connection.refreshCapabilities()
    #expect(!connection.canScanFeeder)
}
