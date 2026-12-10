import CoreGraphics
import Foundation
import BeamScanCore

/// Runs scans: the guided single-card scan, and the shared machinery (progress, cancellation,
/// busy reporting, error reporting) that batch scans use too.
@MainActor
@Observable
final class ScanController {
    private(set) var scanningSide: CardSide?
    /// Current stage of the running scan, nil when idle.
    private(set) var phase: ScanPhase?
    /// Estimated progress of the running scan (0…1); the scanner reports none, see `ScanProgressEstimator`.
    private(set) var progress = 0.0
    /// Which item of a multi-item scan is running, e.g. "Photo 2 of 3"; nil otherwise.
    private(set) var itemLabel: String?
    /// What the quick preview saw: the whole glass and where it found cards (in preview pixels). Shown while the
    /// full scan runs; nil outside a scan.
    private(set) var glassPreview: GlassPreview?

    struct GlassPreview: Sendable {
        let image: CGImage
        let rects: [CGRect]
    }
    /// Several cards were seen on the glass in a single-card front scan; the window asks what to do.
    var severalCards: SeveralCardsFound?

    private let connection: ScannerConnection
    private let settings: OutputSettings
    private let deck: CardDeck
    private let board: StatusBoard
    let processor: ImageProcessor

    /// How often the progress bar advances (about 15 times a second).
    private static let progressTick = Duration.milliseconds(66)
    private var estimator = ScanProgressEstimator(dpi: OutputSettings.defaultDPI)
    private let clock = ContinuousClock()
    private var phaseStart = ContinuousClock.now
    private var ticker: Task<Void, Never>?
    private var task: Task<Void, any Error>?
    /// What the status says when the running scan stops after `cancelForBackground()`.
    private var cancelReason: String?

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
    /// The status poll does not gate scanning: a sleeping printer wakes up for the scan request itself.
    var canStart: Bool { !isScanning }

    /// The resolution to scan at: the chosen one, or the nearest the scanner supports.
    var effectiveDPI: Int { connection.clampedDPI(settings.dpi) }

    /// Passed to `scanPlaten`: shows how long the scanner has kept us waiting.
    var busyReporter: @Sendable (Int) -> Void {
        { [weak self] seconds in
            Task { @MainActor in
                guard let self, self.isScanning else { return }
                let waited = Duration.seconds(seconds).formatted(.units(allowed: [.seconds], width: .abbreviated))
                self.board.status = loc("Scanner is busy, waiting… \(waited)")
            }
        }
    }

    /// Scans `side` of the selected card.
    func scan(_ side: CardSide) async {
        guard canStart else { return }
        // Store the result on the card that was selected when the scan started.
        let cardID = deck.selectedCard.id
        let dpi = effectiveDPI
        let message = side == .front
            ? loc("Scanning the front (\(dpi) dpi)… Do not open the lid.")
            : loc("Scanning the back (\(dpi) dpi)… Do not open the lid.")
        await run(side, status: message) {
            try await self.performScan(side, cardID: cardID)
        }
    }

    /// "Only the Largest": the single-card scan that `severalCards` interrupted, using the largest card.
    func scanLargestOnly(_ found: SeveralCardsFound) async {
        guard canStart else { return }
        severalCards = nil
        let dpi = effectiveDPI
        await run(.front, status: loc("Scanning the front (\(dpi) dpi)… Do not open the lid.")) {
            try await self.performScan(.front, cardID: found.cardID, preview: found.recentPreview(), allowsSeveral: true)
        }
    }

    /// Shared by single and batch scans: progress, cancellation, the stall watchdog and error reporting.
    func run(_ side: CardSide, status message: String, _ operation: @escaping @MainActor () async throws -> Void) async {
        guard canStart else { return }
        scanningSide = side
        startProgress()
        // The scan request is the liveness check; polling would only compete with it for the printer.
        connection.printer.isPaused = true
        defer {
            stopProgress()
            scanningSide = nil
            task = nil
            cancelReason = nil
            connection.printer.isPaused = false
            connection.printer.boost()
        }
        board.status = message
        board.warning = nil
        let work = Task { try await operation() }
        task = work
        do {
            try await work.value
        } catch is CancellationError {
            board.report(cancelReason ?? loc("Scan canceled."))
        } catch {
            board.status = loc("Scan failed.")
            board.present(error)
        }
    }

    func cancel() {
        task?.cancel()
    }

    /// iOS stops the network once the app is in the background, so a running scan is stopped with a clear status.
    func cancelForBackground() {
        guard let task else { return }
        cancelReason = loc("Scan canceled because Beam Scan moved to the background.")
        task.cancel()
    }

    /// Fast low-resolution pass over the whole glass, used only to locate the card(s). A `recent` preview
    /// (taken moments ago, lid still closed) is reused instead of scanning again.
    func previewImage(_ client: ESCLClient, caps: ScannerCapabilities, recent: ScanImage? = nil) async throws -> ScanImage {
        IntelligenceSettings.shared.prewarm()
        if let recent { return recent }
        let previewDPI = caps.platenResolutions.filter { $0 >= 75 }.min() ?? 75
        let data = try await client.scanPlaten(
            dpi: previewDPI, color: try Self.color(.color, supportedBy: caps), capabilities: caps, isPreview: true,
            brightness: settings.brightness, contrast: settings.contrast, onBusy: busyReporter
        )
        return try await processor.load(data, dpi: Double(previewDPI))
    }

    /// The colour mode to request: `preferred` when the scanner offers it, else one it does offer (gray when
    /// it has no colour mode). Throws when the scanner offers none of the image formats Beam Scan reads.
    static func color(_ preferred: ScanColor, supportedBy caps: ScannerCapabilities) throws -> ScanColor {
        guard ScannerCapabilities.preferredFormat(caps.documentFormats) != nil else { throw ScanSetupError.noImageFormat }
        if caps.colorModes.contains(preferred) { return preferred }
        return caps.colorModes.contains(.gray) ? .gray : caps.colorModes.first ?? preferred
    }

    func enter(_ next: ScanPhase) {
        // Finishing a phase jumps to its slice end, which is where the next one starts.
        progress = max(progress, next.slice.lowerBound)
        phase = next
        phaseStart = clock.now
    }

    /// `dpi` overrides the resolution the progress estimate assumes (the chosen one by default). `rects` are the
    /// cards found on the preview; given, they are published with it (`glassPreview`) for a view that shows the glass.
    func expectScan(of cardRect: CGRect?, in preview: ScanImage, dpi: Int? = nil, showing rects: [CGRect]? = nil) {
        if let rects { glassPreview = GlassPreview(image: preview.cgImage, rects: rects) }
        let size = preview.pixelSize
        estimator.areaFraction = cardRect.map { Double($0.width * $0.height) / Double(size.width * size.height) }
        if let dpi { estimator.dpi = dpi }
    }

    /// Starts the scanning phase again for the next item of a multi-item scan; the bar restarts at the
    /// scanning slice and `label` names the item.
    func beginItem(_ label: String) {
        itemLabel = label
        progress = ScanPhase.scanning.slice.lowerBound
        phase = .scanning
        phaseStart = clock.now
    }

    /// What to say about a card touching the glass at `edges`, by what this scanner is known to lose there: nil where
    /// it loses nothing, the measured cut-off where it does, and only a hint for a scanner not yet calibrated.
    /// `names` lists the edges that matter, for the sentence before the advice.
    static func edgeAdvice(touching edges: [AutoCrop.Edge], profile: ScannerProfile) -> (names: String, advice: String)? {
        let cutting = profile.cuttingEdges(edges)
        let shown = cutting ?? edges
        guard !shown.isEmpty else { return nil }
        let names = shown.map(\.title).formatted(.list(type: .and))
        guard cutting != nil else {
            return (names, loc("If that side comes out cut off, move the card 3–5 mm in from the edge and scan again."))
        }
        let millimetres = profile.lostMillimetres(at: shown).formatted(.number.precision(.fractionLength(0...1)))
        return (names, loc("""
            The scanner does not show the outer \(millimetres) mm of the glass there, so that side of the card is cut off. \
            Move the card 3–5 mm in from the edge and scan again.
            """))
    }

    // MARK: - Private

    /// `allowsSeveral` false: a front scan stops after the preview when it shows several cards, and
    /// `severalCards` asks whether to scan them as a batch instead.
    private func performScan(
        _ side: CardSide, cardID: CardEntry.ID, preview recent: ScanImage? = nil, allowsSeveral: Bool = false
    ) async throws {
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        enter(.preview)
        board.status = loc("\(side.title): scanning a quick preview…")
        let preview = try await previewImage(client, caps: caps, recent: recent)
        enter(.locating)
        let analysis = try await processor.analyse(preview, profile: connection.scannerProfile)
        let count = analysis.cardRects.count
        if side == .front, !allowsSeveral, count >= 2 {
            severalCards = SeveralCardsFound(count: count, cardID: cardID, preview: preview)
            board.status = loc("\(count) IDs found")
            return
        }
        let cardRect = analysis.cardRect
        let region = cardRect.map { ESCLClient.region(forPixelRect: $0, dpi: preview.dpi) }
        // A whole-glass scan is large; 600 dpi is plenty to find and cut out the card by hand.
        let dpi = region == nil ? connection.clampedDPI(min(settings.dpi, ScanTuning.wholeGlassMaxDPI)) : effectiveDPI
        board.status = region == nil
            ? loc("\(side.title): no card found, scanning the whole glass at \(dpi) dpi…")
            : loc("\(side.title): card found, scanning only its area at \(dpi) dpi…")
        expectScan(of: cardRect, in: preview)
        enter(.scanning)
        let data = try await client.scanPlaten(
            dpi: dpi, color: try Self.color(settings.color, supportedBy: caps), capabilities: caps, region: region,
            intent: settings.scanIntent, brightness: settings.brightness, contrast: settings.contrast, onBusy: busyReporter
        )
        enter(.processing)
        let image = try await processor.load(data, dpi: Double(dpi))
        try await deck.accept(image, for: side, cardID: cardID, profile: connection.scannerProfile)
        board.status += " " + deck.guidance
        var notes = analysis.warnings.map(\.message)
        if let cardRect, let edge = Self.edgeAdvice(
            touching: AutoCrop.touchedEdges(cardRect, of: preview), profile: connection.scannerProfile
        ) {
            notes.append(loc("The card touches the edge of the glass (\(edge.names)).") + " " + edge.advice)
        }
        board.warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
    }

    private func startProgress() {
        estimator = ScanProgressEstimator(dpi: effectiveDPI)
        progress = 0
        enter(.connecting)
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.progressTick)
                self?.tick()
            }
        }
    }

    private func stopProgress() {
        ticker?.cancel()
        ticker = nil
        phase = nil
        itemLabel = nil
        glassPreview = nil
        progress = 0
    }

    private func tick() {
        guard let phase else { return }
        let elapsed = (clock.now - phaseStart) / .seconds(1)
        progress = max(progress, estimator.progress(in: phase, elapsed: elapsed))
    }
}

/// A scanner whose capabilities rule out the scan this app requests.
enum ScanSetupError: LocalizedError {
    case noImageFormat

    var errorDescription: String? {
        loc("This scanner offers no JPEG, PNG or PDF images, which Beam Scan needs.")
    }
}

/// A single-card front scan whose preview showed `count` cards: scan them as a batch, or only the largest.
struct SeveralCardsFound: Identifiable {
    /// How long the preview may be reused; after that the cards may have been moved.
    static let previewLifetime = Duration.seconds(90)

    let id = UUID()
    let count: Int
    /// The card the interrupted scan was for.
    let cardID: CardEntry.ID
    let preview: ScanImage
    let foundAt = ContinuousClock.now

    /// The preview while it is fresh enough to scan from without looking at the glass again.
    func recentPreview(now: ContinuousClock.Instant = .now) -> ScanImage? {
        now - foundAt <= Self.previewLifetime ? preview : nil
    }
}
