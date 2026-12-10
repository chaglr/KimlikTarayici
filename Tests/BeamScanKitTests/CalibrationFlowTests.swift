import Foundation
import BeamScanCore
import Testing
@testable import BeamScanKit

// Behaviour: a scanner without a built-in profile is offered calibration, a saved calibration is used for that
// scanner's UUID, and Reset to Default removes it again.
// Module: BeamScanKit, ScannerConnection calibration state. Instruction: plan step 2, calibration wizard.

@MainActor
@Test func calibrationIsSavedPerScannerAndReset() async throws {
    let suite = "CalibrationFlowTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let connection = ScannerConnection(defaults: defaults)
    connection.selectedScannerID = ScannerConnection.demoScannerID
    await connection.refreshCapabilities()
    #expect(connection.canCalibrate && connection.suggestsCalibration)

    // The wizard's scans of the demo glass are walked in the simulator: scanning here would turn the demo cards over
    // under DemoScannerTests, which run at the same time.
    var calibrated = ScannerProfile.default
    calibrated.lidLevel = 240
    connection.saveScannerProfile(calibrated)
    #expect(connection.hasSavedProfile && !connection.suggestsCalibration)
    #expect(connection.scannerProfile == calibrated)

    connection.saveScannerProfile(nil)
    #expect(!connection.hasSavedProfile)
    #expect(connection.scannerProfile == .default)
}
