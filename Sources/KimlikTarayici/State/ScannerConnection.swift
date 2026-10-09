import Foundation
import KimlikCore

/// Which scanner to use and how to reach it: discovery, the selected device or typed address, its
/// capabilities and the status monitor.
@MainActor
@Observable
final class ScannerConnection {
    let discovery = ScannerDiscovery()
    let printer = PrinterMonitor()

    var selectedScannerID: String? {
        didSet {
            guard selectedScannerID != oldValue else { return }
            defaults.set(selectedScannerID, for: .scanner)
            forgetScanner()
        }
    }
    /// The typed address in use; changed only by `commitManualAddress`, not on every keystroke.
    private(set) var manualAddress: String
    private(set) var resolutions = ScannerCapabilities.fallback.platenResolutions

    /// The supported resolution nearest `dpi`, from the scanner's list or the fallback list.
    func clampedDPI(_ dpi: Int) -> Int {
        (capabilities ?? ScannerCapabilities.fallback).clampedDPI(dpi)
    }

    static let manualScannerID = "manual"

    private var capabilities: ScannerCapabilities?
    /// Resolved once per scanner; Bonjour resolution is too costly for every status check.
    private var resolvedBaseURL: URL?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedScannerID = defaults.string(for: .scanner)
        manualAddress = defaults.string(for: .manualAddress) ?? ""
    }

    var isManual: Bool { selectedScannerID == Self.manualScannerID }

    /// Changes when another scanner or address is chosen or the network list changes; capabilities are
    /// fetched again then.
    var refreshKey: String {
        "\(selectedScannerID ?? "")|\(manualAddress)|\(discovery.scanners.map(\.id).joined(separator: ","))"
    }

    /// Short device name ("HP OfficeJet"), the typed address, or what is missing.
    var scannerName: String {
        if isManual { return manualAddress.isEmpty ? loc("No IP address entered") : manualAddress }
        return discovery.scanner(matching: selectedScannerID).map { ScannerService.baseName($0.name) }
            ?? loc("Searching for scanner…")
    }

    func commitManualAddress(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard trimmed != manualAddress else { return }
        manualAddress = trimmed
        defaults.set(trimmed, for: .manualAddress)
        forgetScanner()
    }

    func start() {
        discovery.start()
        startMonitoring()
    }

    /// Keeps the remembered scanner (matched by UUID, or by name for selections saved before) or picks the
    /// first discovered one when nothing usable is selected yet.
    func adoptDiscoveredScanner() {
        guard !isManual, let first = discovery.scanners.first else { return }
        let match = discovery.scanner(matching: selectedScannerID)
        if selectedScannerID != (match ?? first).id { selectedScannerID = (match ?? first).id }
    }

    func refreshCapabilities() async {
        guard let client = try? await client(), let caps = try? await client.capabilities() else { return }
        capabilities = caps
        let usable = caps.platenResolutions.filter { $0 >= 100 && $0 <= 1200 }
        resolutions = usable.isEmpty ? ScannerCapabilities.fallback.platenResolutions : usable
    }

    /// Re-resolves the scanner (its IP address may have changed) and checks it again right away.
    func reconnect() async {
        forgetScanner()
        startMonitoring()
        await refreshCapabilities()
    }

    func client() async throws -> ESCLClient {
        ESCLClient(baseURL: try await baseURL())
    }

    func resolvedCapabilities(_ client: ESCLClient) async throws -> ScannerCapabilities {
        if let capabilities { return capabilities }
        let caps = try await client.capabilities()
        capabilities = caps
        return caps
    }

    func baseURL() async throws -> URL {
        if let resolvedBaseURL { return resolvedBaseURL }
        let url: URL
        if isManual {
            guard let manual = ScannerDiscovery.manualURL(manualAddress) else {
                throw ESCLError.unreachable(loc("No scanner address entered"))
            }
            url = manual
        } else {
            let lastKnown = lastKnownURL()
            guard let scanner = discovery.scanner(matching: selectedScannerID) ?? discovery.scanners.first else {
                // Not announced on the network (yet): try where it answered last time.
                if let lastKnown { return lastKnown }
                let message = loc("No AirScan scanner found on the network; enter its IP address manually")
                throw ESCLError.unreachable(discovery.problem ?? message)
            }
            do {
                url = try await discovery.resolve(scanner)
            } catch {
                if let lastKnown { return lastKnown }
                throw error
            }
            rememberURL(url)
        }
        resolvedBaseURL = url
        return url
    }

    // MARK: - Private

    private func forgetScanner() {
        capabilities = nil
        resolvedBaseURL = nil
        printer.reset()
    }

    private func startMonitoring() {
        printer.start(
            resolve: { [weak self] in await self?.lookupForMonitor() ?? .noScanner },
            onTick: { [weak self] in self?.watchConnection() }
        )
    }

    /// A selected scanner whose address cannot be found counts as offline, not as "still searching".
    private func lookupForMonitor() async -> PrinterMonitor.Lookup {
        if let url = try? await baseURL() { return .found(url) }
        let selected = isManual || discovery.scanner(matching: selectedScannerID) != nil
        return selected ? .offline : .noScanner
    }

    /// Where the selected scanner answered last time, kept per scanner id so another scanner never inherits it.
    private func lastKnownURL() -> URL? {
        guard let id = selectedScannerID, let stored = defaults.string(for: .lastScannerURL) else { return nil }
        let parts = stored.split(separator: "\t", maxSplits: 1).map(String.init)
        guard parts.count == 2, parts[0] == id else { return nil }
        return URL(string: parts[1])
    }

    private func rememberURL(_ url: URL) {
        guard let id = selectedScannerID else { return }
        defaults.set("\(id)\t\(url.absoluteString)", for: .lastScannerURL)
    }

    private func watchConnection() {
        // A discovered scanner may have come back under a new address; look it up again.
        guard let since = printer.unreachableSince, !isManual else { return }
        if Date.now.timeIntervalSince(since) > 8 { resolvedBaseURL = nil }
    }
}
