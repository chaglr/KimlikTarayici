import Foundation
import KimlikCore

/// Runs scans: the guided single-card scan, and the shared machinery (progress, cancellation, the stall
/// watchdog, error reporting) that batch scans use too.
@MainActor
@Observable
final class ScanController {
    private(set) var scanningSide: CardSide?
    /// Current stage of the running scan, nil when idle.
    private(set) var phase: ScanPhase?
    /// Estimated progress of the running scan (0…1); the scanner reports none, see `ScanProgressEstimator`.
    private(set) var progress = 0.0

    private let connection: ScannerConnection
    private let settings: OutputSettings
    private let deck: CardDeck
    private let board: StatusBoard
    let processor: ImageProcessor

    private var estimator = ScanProgressEstimator(dpi: 300)
    private let clock = ContinuousClock()
    private var phaseStart = ContinuousClock.now
    private var ticker: Task<Void, Never>?
    private var task: Task<Void, any Error>?
    /// Set when the watchdog stopped a scan because the scanner went silent.
    private var stalled = false

    init(
        connection: ScannerConnection, settings: OutputSettings, deck: CardDeck, board: StatusBoard,
        processor: ImageProcessor = .shared
    ) {
        self.connection = connection
        self.settings = settings
        self.deck = deck
        self.board = board
        self.processor = processor
    }

    var isScanning: Bool { scanningSide != nil }
    /// Scanning makes no sense while the scanner is known to be unreachable.
    var canStart: Bool { !isScanning && connection.printer.health != .unreachable }

    /// Scans `side` of the selected card.
    func scan(_ side: CardSide) async {
        guard canStart else { return }
        // Store the result on the card that was selected when the scan started.
        let cardID = deck.selectedCard.id
        let dpi = settings.dpi
        let message = side == .front
            ? loc("Scanning the front (\(dpi) dpi)… Do not open the lid.")
            : loc("Scanning the back (\(dpi) dpi)… Do not open the lid.")
        await run(side, status: message) {
            try await self.performScan(side, cardID: cardID)
        }
    }

    /// Shared by single and batch scans: progress, cancellation, the stall watchdog and error reporting.
    func run(_ side: CardSide, status message: String, _ operation: @escaping @MainActor () async throws -> Void) async {
        guard canStart else { return }
        scanningSide = side
        stalled = false
        startProgress()
        defer { stopProgress(); scanningSide = nil; task = nil }
        board.status = message
        board.warning = nil
        let work = Task { try await operation() }
        task = work
        do {
            try await work.value
        } catch is CancellationError {
            if stalled {
                board.status = loc("Scan stopped.")
                let silence = ScannerConnection.stallLimit.formatted(.units(allowed: [.seconds], width: .wide))
                board.warning = loc("Lost connection to the scanner: no response for \(silence).") + " "
                    + loc("The printer may be asleep, or its Wi-Fi connection may have dropped. Wake the printer and scan again.")
            } else {
                board.status = loc("Scan canceled.")
            }
        } catch {
            board.status = loc("Scan failed.")
            board.present(error)
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// The watchdog found the scanner silent for too long.
    func stall() {
        guard isScanning else { return }
        stalled = true
        task?.cancel()
    }

    /// Fast low-resolution pass over the whole glass, used only to locate the card(s).
    func previewImage(_ client: ESCLClient, caps: ScannerCapabilities) async throws -> ScanImage {
        let previewDPI = caps.platenResolutions.filter { $0 >= 75 }.min() ?? 75
        let data = try await client.scanPlaten(dpi: previewDPI, color: .color, capabilities: caps)
        return try await processor.load(data, dpi: Double(previewDPI))
    }

    func enter(_ next: ScanPhase) {
        // Finishing a phase jumps to its slice end, which is where the next one starts.
        progress = max(progress, next.slice.lowerBound)
        phase = next
        phaseStart = clock.now
    }

    func expectScan(of cardRect: CGRect?, in preview: ScanImage) {
        let size = preview.pixelSize
        estimator.areaFraction = cardRect.map { Double($0.width * $0.height) / Double(size.width * size.height) }
    }

    /// Why a card at the edge of the glass is a problem, after the sentence naming the edges.
    static var edgeAdvice: String {
        loc("""
            The scanner cannot see the outermost ~2 mm of the glass, so that side of the card is cut off. \
            Move the card 3–5 mm in from the edge and scan again.
            """)
    }

    // MARK: - Private

    private func performScan(_ side: CardSide, cardID: CardEntry.ID) async throws {
        let dpi = settings.dpi
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        enter(.preview)
        board.status = loc("\(side.title): scanning a quick preview…")
        let preview = try await previewImage(client, caps: caps)
        enter(.locating)
        let analysis = try await processor.analyse(preview)
        let cardRect = analysis.cardRect
        let region = cardRect.map { ESCLClient.region(forPixelRect: $0, dpi: preview.dpi) }
        board.status = region == nil
            ? loc("\(side.title): no card found, scanning the whole glass at \(dpi) dpi…")
            : loc("\(side.title): card found, scanning only its area at \(dpi) dpi…")
        expectScan(of: cardRect, in: preview)
        enter(.scanning)
        let data = try await client.scanPlaten(dpi: dpi, color: settings.color, capabilities: caps, region: region)
        enter(.processing)
        let image = try await processor.load(data, dpi: Double(dpi))
        try await deck.accept(image, for: side, cardID: cardID)
        board.status += " " + deck.guidance
        var notes = analysis.warnings.map(\.message)
        if let cardRect {
            let edges = AutoCrop.touchedEdges(cardRect, of: preview).map(\.title)
            if !edges.isEmpty {
                notes.append(loc("The card touches the edge of the glass (\(edges.formatted(.list(type: .and)))).") + " " + Self.edgeAdvice)
            }
        }
        board.warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

    private func startProgress() {
        estimator = ScanProgressEstimator(dpi: settings.dpi)
        progress = 0
        enter(.connecting)
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(66))
                self?.tick()
            }
        }
    }

    private func stopProgress() {
        ticker?.cancel()
        ticker = nil
        phase = nil
        progress = 0
    }

    private func tick() {
        guard let phase else { return }
        let elapsed = (clock.now - phaseStart) / .seconds(1)
        progress = max(progress, estimator.progress(in: phase, elapsed: elapsed))
    }
}
