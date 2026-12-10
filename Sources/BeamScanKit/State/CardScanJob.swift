import Foundation
import BeamScanCore

/// The Shortcuts scan: the batch fronts pass and the "One PDF" export, run without a window. It builds its own
/// models (not `AppState`, whose shared callbacks belong to the window) from the saved settings and scanner.
@MainActor
enum CardScanJob {
    struct Result {
        let data: Data
        let fileName: String
    }

    /// Scans every card on the glass (fronts only) with the remembered scanner and returns the page PDF.
    static func run(defaults: UserDefaults = .standard) async throws -> Result {
        let connection = ScannerConnection(defaults: defaults)
        guard connection.selectedScannerID != nil else {
            throw CardScanError(message: loc("No scanner chosen yet. Open Beam Scan and choose your scanner first."))
        }
        let board = StatusBoard()
        let settings = OutputSettings(defaults: defaults)
        settings.use(.multi)
        let deck = CardDeck(board: board, settings: settings)
        let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
        let export = ExportService(deck: deck, settings: settings, board: board, defaults: defaults)
        let batch = BatchController(
            scanner: scanner, connection: connection, settings: settings, deck: deck, board: board, export: export
        )
        // Browse briefly, so a scanner whose address changed since it was remembered is still found.
        connection.discovery.start()
        defer { connection.discovery.stop() }
        if !connection.isManual, !connection.isDemo {
            for _ in 0..<30 where connection.discovery.scanner(matching: connection.selectedScannerID) == nil {
                try await Task.sleep(for: .milliseconds(100))
            }
        }
        await connection.refreshCapabilities()
        settings.adopt(resolutions: connection.resolutions)
        do {
            try await batch.scanFrontsOnly()
            guard let pdf = try await export.pagePDF() else {
                throw CardScanError(message: board.warning ?? board.status)
            }
            return Result(data: pdf.data, fileName: pdf.fileName)
        } catch let error as CardScanError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw CardScanError(message: error.localizedDescription)
        }
    }
}

// MARK: - Shortcuts

extension BatchController {
    /// The Shortcuts scan: the fronts pass without the backs step, its cards put on one page. Unlike `runStep`, errors
    /// are thrown, not shown; a pass that found no card throws with the board's warning.
    func scanFrontsOnly() async throws {
        guard scanner.canStart else { throw CancellationError() }
        restart()
        try await withTaskCancellationHandler {
            try await performScan(.front, pass: loc("Fronts"), preview: nil)
        } onCancel: {
            Task { @MainActor in self.scanner.cancel() }
        }
        guard !session.items.isEmpty else { throw CardScanError(message: board.warning ?? board.status) }
        session.layout = .onePage
        commitCards()
        session.phase = .done
    }
}

/// Why the Shortcuts scan failed, in the app's language.
struct CardScanError: LocalizedError, CustomLocalizedStringResourceConvertible {
    let message: String

    var errorDescription: String? { message }
    var localizedStringResource: LocalizedStringResource { "\(message)" }
}
