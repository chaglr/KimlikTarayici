import AppKit
import KimlikCore
import UniformTypeIdentifiers

@MainActor
@Observable
// swiftlint:disable:next type_body_length
final class AppState {
    let discovery = ScannerDiscovery()
    let templates = TemplateStore()
    let printer = PrinterMonitor()
    /// The card whose type is asked for ("Ne taradınız?") right after its first scan.
    var cardAwaitingTemplate: CardEntry.ID?
    var showsTemplateManager = false
    /// Tekli: one card at a time (guided). Çoklu: several cards per pass, see `AppState+Batch`.
    var scanMode = ScanMode.single {
        didSet {
            guard scanMode == .multi, batch.phase == .fronts, !isScanning else { return }
            status = loc("Kartları yerleştirip “Ön Yüzleri Tara”ya basın.")
        }
    }
    var batch = BatchSession()
    /// Shown in its own banner until the next scan, so later status messages cannot hide it.
    var warning: String?

    var cards: [CardEntry]
    var selectedCardID: CardEntry.ID?
    private(set) var scanningSide: CardSide?
    /// Current stage of the running scan, nil when idle.
    private(set) var scanPhase: ScanPhase?
    /// Estimated progress of the running scan (0…1); the scanner reports none, see `ScanProgressEstimator`.
    private(set) var scanProgress = 0.0
    private var progressEstimator = ScanProgressEstimator(dpi: 300)
    private var phaseStart = Date()
    private var progressTicker: Task<Void, Never>?
    /// A4 fits four ID cards (front and back) at real size; more are allowed but shrink.
    static let realSizeCardLimit = 4
    private(set) var resolutions = ScannerCapabilities.fallback.platenResolutions
    var status = loc("Kartı camın üzerine, kenarlardan 3–5 mm uzağa koyun ve “Sıradakini Tara”ya basın.")

    var selectedScannerID: String? {
        didSet { defaults.set(selectedScannerID, forKey: "scanner"); forgetScanner() }
    }
    var manualAddress: String {
        didSet { defaults.set(manualAddress, forKey: "manualAddress"); forgetScanner() }
    }
    var dpi: Int { didSet { defaults.set(dpi, forKey: "dpi") } }
    var color: ScanColor { didSet { defaults.set(color.rawValue, forKey: "color") } }
    var arrangement: Arrangement { didSet { defaults.set(arrangement.rawValue, forKey: "arrangement") } }
    var sizeMode: SizeMode { didSet { defaults.set(sizeMode.rawValue, forKey: "sizeMode") } }
    var fileSizeLimit: FileSizeLimit { didSet { defaults.set(fileSizeLimit.rawValue, forKey: "fileSizeLimit") } }

    private var capabilities: ScannerCapabilities?
    /// Resolved once per scanner; Bonjour resolution opens a connection, too costly for every status check.
    var resolvedBaseURL: URL?
    var scanTask: Task<Void, any Error>?
    /// Set when the watchdog stopped a scan because the scanner went silent.
    var scanStalled = false
    /// How long the scanner may stay silent during a scan before the scan is abandoned.
    static let stallLimit: TimeInterval = 20
    private let defaults = UserDefaults.standard
    let processor = ImageProcessor.shared

    static let manualScannerID = "manual"
    /// "%100" in Turkish, "100 %" in German: printing and saving always use real size.
    static var fullScale: String { 1.0.formatted(.percent) }

    init() {
        selectedScannerID = defaults.string(forKey: "scanner")
        manualAddress = defaults.string(forKey: "manualAddress") ?? ""
        dpi = defaults.object(forKey: "dpi") as? Int ?? 300
        color = ScanColor(rawValue: defaults.string(forKey: "color") ?? "") ?? .color
        arrangement = Arrangement(rawValue: defaults.string(forKey: "arrangement") ?? "") ?? .automatic
        sizeMode = SizeMode(rawValue: defaults.string(forKey: "sizeMode") ?? "") ?? .actual
        fileSizeLimit = FileSizeLimit(rawValue: defaults.object(forKey: "fileSizeLimit") as? Int ?? -1) ?? .twoMB
        cards = [CardEntry()]
        selectedCardID = cards.first?.id
    }

    var isScanning: Bool { scanningSide != nil }

    func forgetScanner() {
        capabilities = nil
        resolvedBaseURL = nil
        printer.reset()
    }

    var selectedIndex: Int {
        cards.firstIndex { $0.id == selectedCardID } ?? 0
    }

    var selectedCard: CardEntry { cards[selectedIndex] }

    func image(for side: CardSide) -> ScanImage? { selectedCard.images[side]?.current }

    /// Every loaded side in page order: card by card, front then back.
    var pageImages: [ScanImage] { cards.flatMap(\.pageImages) }

    /// Layout of whatever is loaded so far, for the preview and the PDF.
    var layout: PageLayout? {
        let sizes = cards.map { $0.pageImages.map(\.sizeInMillimeters) }.filter { !$0.isEmpty }
        guard !sizes.isEmpty else { return nil }
        return PageLayout(cards: sizes, arrangement: arrangement, sizeMode: sizeMode)
    }

    var canSave: Bool { !pageImages.isEmpty && !isScanning }

    func startDiscovery() {
        discovery.start()
    }

    /// Picks the first discovered scanner when nothing usable is selected yet.
    func adoptDiscoveredScanner() {
        let ids = discovery.scanners.map(\.id)
        if selectedScannerID == nil || (selectedScannerID != Self.manualScannerID && !ids.contains(selectedScannerID ?? "")) {
            if let first = ids.first { selectedScannerID = first }
        }
    }

    func refreshCapabilities() async {
        guard let client = try? await client() else { return }
        if let caps = try? await client.capabilities() {
            capabilities = caps
            resolutions = caps.platenResolutions.filter { $0 >= 100 && $0 <= 1200 }
            if !resolutions.contains(dpi) { dpi = resolutions.min { abs($0 - 300) < abs($1 - 300) } ?? 300 }
        }
    }

    func scan(_ side: CardSide) async {
        guard canStartScan else { return }
        // Store the result on the card that was selected when the scan started.
        let cardID = selectedCard.id
        let message = side == .front
            ? loc("Ön yüz taranıyor (\(dpi) dpi)… Kapağı açmayın.")
            : loc("Arka yüz taranıyor (\(dpi) dpi)… Kapağı açmayın.")
        await runScan(side, status: message) {
            try await self.performScan(side, cardID: cardID)
        }
    }

    /// Shared by single and batch scans: progress, cancellation, the stall watchdog and error reporting.
    func runScan(_ side: CardSide, status message: String, _ operation: @escaping @MainActor () async throws -> Void) async {
        guard canStartScan else { return }
        scanningSide = side
        scanStalled = false
        startProgress()
        defer { stopProgress(); scanningSide = nil; scanTask = nil }
        status = message
        warning = nil
        let work = Task { try await operation() }
        scanTask = work
        do {
            try await work.value
        } catch is CancellationError {
            if scanStalled {
                status = loc("Tarama durduruldu.")
                warning = loc("Tarayıcıyla bağlantı koptu: \(Int(Self.stallLimit)) saniyedir yanıt yok.") + " "
                    + loc("Yazıcı uykuda olabilir ya da Wi-Fi bağlantısı kopmuş olabilir. Yazıcıyı uyandırıp yeniden tarayın.")
            } else {
                status = loc("Tarama iptal edildi.")
            }
        } catch {
            status = loc("Tarama başarısız.")
            present(error)
        }
    }

    private func performScan(_ side: CardSide, cardID: CardEntry.ID) async throws {
        do {
            let client = try await client()
            let caps = try await resolvedCapabilities(client)
            enter(.preview)
            status = loc("\(side.title): hızlı ön izleme taranıyor…")
            let preview = try await previewImage(client, caps: caps)
            enter(.locating)
            let analysis = try await processor.analyse(preview)
            let cardRect = analysis.cardRect
            let region = cardRect.map { ESCLClient.region(forPixelRect: $0, dpi: preview.dpi) }
            status = region == nil
                ? loc("\(side.title): kart bulunamadı, tüm cam \(dpi) dpi taranıyor…")
                : loc("\(side.title): kart bulundu, yalnızca kart bölgesi \(dpi) dpi taranıyor…")
            expectScan(of: cardRect, in: preview)
            enter(.scanning)
            let data = try await client.scanPlaten(dpi: dpi, color: color, capabilities: caps, region: region)
            enter(.processing)
            let image = try await processor.load(data, dpi: Double(dpi))
            try await accept(image, for: side, cardID: cardID)
            status += " " + guidance
            var notes = analysis.warnings.map(\.message)
            if let cardRect {
                let edges = AutoCrop.touchedEdges(cardRect, of: preview).map(\.title)
                if !edges.isEmpty {
                    notes.append(loc("Kart camın kenarına dayalı (\(edges.joined(separator: ", "))).") + " " + Self.edgeAdvice)
                }
            }
            warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
        }
    }

    func importFile(_ side: CardSide) async {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.jpeg, .png, .tiff, .heic, .pdf]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let cardID = selectedCard.id
            let image = try await processor.load(contentsOf: url)
            try await accept(image, for: side, cardID: cardID)
        } catch {
            present(error)
        }
    }

    func rotate(_ side: CardSide) async {
        await edit(side) { await $0.rotated($1) }
    }

    func reset(_ side: CardSide) async {
        guard await edit(side, { await $0.restored($1) }) else { return }
        status = loc("Orijinal tarama geri geldi. Kartın çevresini fareyle sürükleyerek seçebilirsiniz.")
    }

    func crop(_ side: CardSide, to pixelRect: CGRect) async {
        guard await edit(side, { await $0.cropped($1, to: pixelRect) }) else { return }
        status = loc("Elle kırpıldı. PDF kaydetmeden önce iki yüzü kontrol edin.")
    }

    /// Replaces a side of the selected card with an edited copy made off the main actor.
    @discardableResult
    private func edit(
        _ side: CardSide, _ change: @Sendable (ImageProcessor, SideImage) async -> SideImage?
    ) async -> Bool {
        let cardID = selectedCard.id
        guard let current = selectedCard.images[side], let edited = await change(processor, current),
              let index = cards.firstIndex(where: { $0.id == cardID }) else { return false }
        cards[index].images[side] = edited
        return true
    }

    func savePDF() async {
        guard canSave, let layout else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = fileBaseName + ".pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try await processor.writePDF(outputPages, to: url, limit: fileSizeLimit)
            let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            let size = ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
            status = loc("Kaydedildi: \(url.lastPathComponent) — \(size) · A4 · \(layout.arrangement.title)")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        } catch {
            present(error)
        }
    }

    /// Sends the page straight to a printer at 100 % scale (real card size).
    func printPage() async {
        let pages = outputPages
        guard canSave, !pages.isEmpty else { return }
        do {
            // Full quality for paper.
            let data = try await processor.pdfData(pages)
            try PagePrinter.print(data, jobTitle: fileBaseName)
            status = loc("Yazdırma işi gönderildi (A4, \(Self.fullScale) ölçek – kartlar gerçek boyutta).")
        } catch {
            present(error)
        }
    }

    // MARK: - Private

    private func accept(_ image: ScanImage, for side: CardSide, cardID: CardEntry.ID) async throws {
        // Front and back are the same card, so the side already scanned tells the size to expect.
        let otherSide: CardSide = side == .front ? .back : .front
        let expected = cards.first { $0.id == cardID }?.images[otherSide]?.cardSize
        let (sideImage, card) = try await processor.extractCard(from: image, expectedSize: expected)
        guard let index = cards.firstIndex(where: { $0.id == cardID }) else { return }
        cards[index].images[side] = sideImage
        if cards[index].template == nil { cardAwaitingTemplate = cardID }
        let size = card.image.sizeInMillimeters
        let label = "\(cards[index].name) – \(side.inlineTitle)"
        guard card.foundEdges else {
            status = loc("\(label): kart sınırı bulunamadı. Görüntüde kartın çevresini fareyle sürükleyerek kırpın.")
            return
        }
        var parts = [loc("\(label) kırpıldı (\(size.width.oneDecimal) × \(size.height.oneDecimal) mm).")]
        if abs(card.correctedAngle) >= 0.3 { parts.append(loc("\(abs(card.correctedAngle).oneDecimal)° eğiklik düzeltildi.")) }
        if card.quarterTurns != 0 { parts.append(loc("Yazıya göre \(card.quarterTurns * 90)° çevrildi.")) }
        if card.sizeMismatch, let expected {
            parts.append(loc("""
                Uyarı: diğer yüzle ölçü uyuşmuyor (beklenen \(expected.width.oneDecimal) × \(expected.height.oneDecimal) mm); \
                kırpmayı kontrol edin.
                """))
        }
        status = parts.joined(separator: " ")
    }

    func client() async throws -> ESCLClient {
        ESCLClient(baseURL: try await baseURL())
    }

    func baseURL() async throws -> URL {
        if let resolvedBaseURL { return resolvedBaseURL }
        let url: URL
        if selectedScannerID == Self.manualScannerID {
            guard let manual = ScannerDiscovery.manualURL(manualAddress) else {
                throw ESCLError.unreachable(loc("Tarayıcı adresi girilmedi"))
            }
            url = manual
        } else {
            let lastKnown = defaults.url(forKey: "lastScannerURL")
            guard let scanner = discovery.scanners.first(where: { $0.id == selectedScannerID }) ?? discovery.scanners.first
            else {
                // Not announced on the network (yet): try where it answered last time.
                if let lastKnown { return lastKnown }
                throw ESCLError.unreachable(loc("Ağda AirScan tarayıcı bulunamadı; IP adresini elle girin"))
            }
            do {
                url = try await discovery.resolve(scanner)
            } catch {
                if let lastKnown { return lastKnown }
                throw error
            }
            defaults.set(url, forKey: "lastScannerURL")
        }
        resolvedBaseURL = url
        return url
    }

    /// Fast low-resolution pass over the whole glass, used only to locate the card.
    func previewImage(_ client: ESCLClient, caps: ScannerCapabilities) async throws -> ScanImage {
        let previewDPI = caps.platenResolutions.filter { $0 >= 75 }.min() ?? 75
        let data = try await client.scanPlaten(dpi: previewDPI, color: .color, capabilities: caps)
        return try await processor.load(data, dpi: Double(previewDPI))
    }

    func resolvedCapabilities(_ client: ESCLClient) async throws -> ScannerCapabilities {
        if let capabilities { return capabilities }
        let caps = try await client.capabilities()
        capabilities = caps
        return caps
    }

    func present(_ error: any Error) {
        let alert = NSAlert()
        alert.messageText = loc("İşlem tamamlanamadı")
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}

// MARK: - Scan progress

extension AppState {
    private func startProgress() {
        progressEstimator = ScanProgressEstimator(dpi: dpi)
        scanProgress = 0
        enter(.connecting)
        progressTicker?.cancel()
        progressTicker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(66))
                self?.tickProgress()
            }
        }
    }

    private func stopProgress() {
        progressTicker?.cancel()
        progressTicker = nil
        scanPhase = nil
        scanProgress = 0
    }

    func enter(_ phase: ScanPhase) {
        // Finishing a phase jumps to its slice end, which is where the next one starts.
        scanProgress = max(scanProgress, phase.slice.lowerBound)
        scanPhase = phase
        phaseStart = Date()
    }

    func expectScan(of cardRect: CGRect?, in preview: ScanImage) {
        let size = preview.pixelSize
        progressEstimator.areaFraction = cardRect.map { Double($0.width * $0.height) / Double(size.width * size.height) }
    }

    private func tickProgress() {
        guard let phase = scanPhase else { return }
        let value = progressEstimator.progress(in: phase, elapsed: Date().timeIntervalSince(phaseStart))
        scanProgress = max(scanProgress, value)
    }
}
