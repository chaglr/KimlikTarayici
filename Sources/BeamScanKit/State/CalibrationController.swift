import Foundation
import BeamScanCore

/// The calibration wizard's steps: three whole-glass scans through the usual scan path (progress, cancellation, the
/// scanner's busy wait), measured with `Calibration`, then a summary to save or discard.
@MainActor
@Observable
final class CalibrationController {
    enum Step: Int, CaseIterable {
        case emptyGlass, topLeft, bottomRight, summary
    }

    /// Resolution of the calibration scans: fine enough for a tenth of a millimetre, quick on a whole glass.
    static let dpi = 300

    private(set) var step = Step.emptyGlass
    /// Why the last scan of this step could not be measured; the step stays.
    private(set) var problem: String?
    private(set) var result: Calibration.Result?
    private var glass: Calibration.Glass?
    private var topLeft: Calibration.Card?

    private let scanner: ScanController
    private let connection: ScannerConnection
    private let board: StatusBoard

    init(scanner: ScanController, connection: ScannerConnection, board: StatusBoard) {
        self.scanner = scanner
        self.connection = connection
        self.board = board
    }

    /// The scanner's built-in profile, not a calibration saved before: a new calibration starts from scratch.
    private var base: ScannerProfile { .automatic(makeAndModel: connection.scannerCapabilities?.makeAndModel) }

    /// Scans the glass for the current step and measures it.
    func scan() async {
        problem = nil
        await scanner.run(.front, status: loc("Calibrating: scanning the whole glass…")) { [self] in
            do {
                try await measure(try await wholeGlass())
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    func save() {
        guard let result else { return }
        connection.saveScannerProfile(result.profile)
    }

    private func measure(_ image: ScanImage) async throws {
        let processor = scanner.processor, base = base
        switch step {
        case .emptyGlass:
            glass = try await processor.run { Calibration.glass(image) }
            if glass == nil { problem = loc("The lid seems to be open. Close the lid and scan again.") }
        case .topLeft, .bottomRight:
            guard let glass else { return }
            let corner: Calibration.Corner = step == .topLeft ? .topLeft : .bottomRight
            let profile = Calibration.measuring(base: base, glass: glass)
            let card = try await processor.run { Calibration.card(in: image, corner: corner, profile: profile) }
            guard let card else {
                // Named as the sheet names it (see CalibrationGuide): the scanner's marked corner, then its opposite.
                problem = step == .topLeft
                    ? loc("No ID card found in the marked corner. Press the card into that corner as shown and scan again.")
                    : loc("No ID card found in the opposite corner. Press the card into that corner as shown and scan again.")
                return
            }
            if step == .topLeft {
                topLeft = card
            } else if let topLeft {
                result = Calibration.result(glass: glass, topLeft: topLeft, bottomRight: card, base: base)
            }
        case .summary:
            return
        }
        guard problem == nil, let next = Step(rawValue: step.rawValue + 1) else { return }
        step = next
        board.status = loc("Ready")
    }

    private func wholeGlass() async throws -> ScanImage {
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        let dpi = connection.clampedDPI(Self.dpi)
        let data = try await client.scanPlaten(
            dpi: dpi, color: try ScanController.color(.color, supportedBy: caps), capabilities: caps, onBusy: scanner.busyReporter
        )
        return try await scanner.processor.load(data, dpi: Double(dpi))
    }
}
