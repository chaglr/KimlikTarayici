import Foundation
import BeamScanCore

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
        (capabilities?.caps ?? ScannerCapabilities.fallback).clampedDPI(dpi)
    }

    static let manualScannerID = "manual"
    /// The built-in sample scanner (`DemoScanner`), for App Review and for trying the app without hardware.
    static let demoScannerID = DemoScanner.scannerID
    /// A remembered address is checked with a short request: the printer monitor asks every few seconds.
    private static let identityCheckTimeout: TimeInterval = 5
    /// Resolutions offered in the app; other values a scanner reports are left out.
    static let usableResolutions = 100...1200
    /// Seconds a discovered scanner may stay unreachable before its address is looked up again.
    static let reresolveDelay: TimeInterval = 8
    /// How long the search may find nothing before the Demo Scanner is offered.
    static let demoOfferDelay = Duration.seconds(10)
    /// The search has run for `demoOfferDelay`.
    var hasSearchedLong = false

    /// The selected scanner's capabilities and the address they were read from.
    private var capabilities: (url: URL, caps: ScannerCapabilities)?
    /// The selected scanner whose saved address answered as another device; reported until it is found or re-chosen.
    private var mismatchedScannerID: String?
    /// Resolved once per scanner; Bonjour resolution is too costly for every status check.
    private var resolvedBaseURL: URL?
    /// Bumped whenever another scanner or address is chosen: a lookup started before must not store its
    /// result, or the old scanner's address or capabilities would be used for the new one.
    private var generation = 0
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        selectedScannerID = defaults.string(for: .scanner)
        manualAddress = defaults.string(for: .manualAddress) ?? ""
    }

    var scannerCapabilities: ScannerCapabilities? { capabilities?.caps }
    /// False once the scanner is known to have no feeder that takes A4 (`Documents.validateFeeder`); while its
    /// capabilities are unknown the feeder stays offered.
    var canScanFeeder: Bool { capabilities.map { (try? Documents.validateFeeder($0.caps)) != nil } ?? true }

    /// Detection and cutting values for the selected scanner: the one saved for its UUID, else the HP OfficeJet 5200's
    /// for that model and the generic one for any other (or before its capabilities are known).
    var scannerProfile: ScannerProfile {
        ScannerProfile.profile(for: capabilities?.caps, saved: savedProfiles)
    }

    /// Saves a calibrated profile for the selected scanner; nil goes back to the automatic one.
    func saveScannerProfile(_ profile: ScannerProfile?) {
        defaults.set(ScannerProfile.saving(profile, for: capabilities?.caps, in: savedProfiles), for: .scannerProfiles)
        profileRevision += 1
    }

    /// Bumped by every save, so views reading the saved profiles update; defaults are not observed.
    private var profileRevision = 0
    private var savedProfiles: [String: Any] {
        _ = profileRevision
        return defaults.dictionary(forKey: DefaultsKey.scannerProfiles.rawValue) ?? [:]
    }

    /// A calibration is saved for the selected scanner.
    var hasSavedProfile: Bool { ScannerProfile.isSaved(for: capabilities?.caps, in: savedProfiles) }
    /// The selected scanner reports a UUID, so a calibration can be saved for it.
    var canCalibrate: Bool { capabilities?.caps.uuid != nil }
    /// Worth suggesting a calibration: the scanner can keep one, has none, and no built-in profile fits its model.
    var suggestsCalibration: Bool {
        canCalibrate && !hasSavedProfile && ScannerProfile.automatic(makeAndModel: capabilities?.caps.makeAndModel) == .default
    }

    var isManual: Bool { selectedScannerID == Self.manualScannerID }
    var isDemo: Bool { selectedScannerID == Self.demoScannerID }

    /// The remembered scanner while it is not announced (asleep or off), so the device picker still shows the selection.
    var offlineScannerID: String? {
        guard let id = selectedScannerID, !isManual, !isDemo, discovery.scanner(matching: id) == nil else { return nil }
        return id
    }

    /// Changes when another scanner or address is chosen or the network list changes; capabilities are
    /// fetched again then.
    var refreshKey: String {
        "\(selectedScannerID ?? "")|\(manualAddress)|\(discovery.scanners.map { $0.id + $0.type }.joined(separator: ","))"
    }

    /// Short device name ("HP OfficeJet"), the typed address, or what is missing.
    var scannerName: String {
        if isManual { return manualAddress.isEmpty ? loc("No IP address entered") : manualAddress }
        if isDemo { return loc("Demo Scanner") }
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
        Task {
            try? await Task.sleep(for: Self.demoOfferDelay)
            hasSearchedLong = true
        }
    }

    /// Nothing found after a while, nothing typed or chosen instead: "Try the Demo Scanner" is worth offering.
    var offersDemoScanner: Bool { hasSearchedLong && discovery.scanners.isEmpty && !isManual && !isDemo }

    /// Keeps the remembered scanner (matched by UUID, or by name for selections saved before), also while it
    /// is not announced (asleep or off); picks the first discovered one only when nothing is selected.
    func adoptDiscoveredScanner() {
        guard !isManual, !isDemo else { return }
        if let match = discovery.scanner(matching: selectedScannerID) {
            if selectedScannerID != match.id { selectedScannerID = match.id }
        } else if selectedScannerID == nil, let first = discovery.scanners.first {
            selectedScannerID = first.id
        }
    }

    func refreshCapabilities() async {
        let started = generation
        guard let client = try? await client(), let caps = try? await client.capabilities(),
              started == generation else { return }
        capabilities = (client.baseURL, caps)
        rememberURL(client.baseURL, for: selectedScannerID, caps: caps)
        let usable = caps.platenResolutions.filter { Self.usableResolutions.contains($0) }
        resolutions = usable.isEmpty ? ScannerCapabilities.fallback.platenResolutions : usable
    }

    /// Re-resolves the scanner (its IP address may have changed) and checks it again right away.
    func reconnect() async {
        forgetScanner()
        startMonitoring()
        await refreshCapabilities()
    }

    var trustID: String {
        isManual ? "manual:" + (ScannerDiscovery.manualURL(manualAddress)?.absoluteString ?? manualAddress)
            : selectedScannerID ?? discovery.scanners.first?.id ?? "unselected"
    }

    func client() async throws -> ESCLClient {
        ESCLClient(baseURL: try await baseURL(), scannerID: trustID)
    }

    func resolvedCapabilities(_ client: ESCLClient) async throws -> ScannerCapabilities {
        if let capabilities, capabilities.url == client.baseURL { return capabilities.caps }
        let started = generation
        let caps = try await client.capabilities()
        if started == generation {
            capabilities = (client.baseURL, caps)
            rememberURL(client.baseURL, for: selectedScannerID, caps: caps)
        }
        return caps
    }

    func baseURL() async throws -> URL {
        if let cached = cachedBaseURL() { return cached }
        if isManual { return try await manualBaseURL() }
        let started = generation
        let scannerID = selectedScannerID
        let lastKnown = lastKnownScanner(for: scannerID)
        // Only the selected scanner: another one's address must never be used or remembered in its place.
        let candidate = scannerID == nil ? discovery.scanners.first : discovery.scanner(matching: scannerID)
        guard let scanner = candidate else {
            // Not announced on the network (asleep or not yet seen): try where it answered last time.
            if let lastKnown { return try await verifiedURL(lastKnown, generation: started) }
            if let scannerID, scannerID == mismatchedScannerID { throw ESCLError.identityChanged }
            let message = loc("No AirScan scanner found on the network; enter its IP address manually")
            throw ESCLError.unreachable(discovery.problem ?? message)
        }
        let url: URL
        do {
            url = try await discovery.resolve(scanner)
        } catch {
            // Another scanner was chosen meanwhile: look that one up instead.
            guard started == generation else { return try await baseURL() }
            if let lastKnown { return try await verifiedURL(lastKnown, generation: started) }
            throw error
        }
        guard started == generation else { return try await baseURL() }
        if let current = discovery.scanner(matching: scanner.id), current.type != scanner.type {
            return try await baseURL()
        }
        let reachable = try await reachableURL(url, for: scanner)
        resolvedBaseURL = reachable
        return reachable
    }

    // MARK: - Private

    /// The typed address. Without a port, the usual eSCL ports are tried in turn (`ScannerService.manualCandidates`);
    /// the first that answers with capabilities is kept. If none answers, the last one is used, so the status check
    /// reports why.
    private func manualBaseURL() async throws -> URL {
        let candidates = ScannerService.manualCandidates(manualAddress)
        guard let last = candidates.last else { throw ESCLError.unreachable(loc("No scanner address entered")) }
        let started = generation
        for url in candidates.dropLast() {
            let probe = ESCLClient(baseURL: url, requestTimeout: Self.identityCheckTimeout, scannerID: trustID)
            if (try? await probe.capabilities()) != nil {
                if started == generation { resolvedBaseURL = url }
                return url
            }
        }
        if started == generation { resolvedBaseURL = last }
        return last
    }

    /// An HTTPS announcement is used while its secure connection works. If that cannot be set up, the same
    /// printer's plain HTTP address is used. Other errors keep the HTTPS address: the status check reports them.
    private func reachableURL(_ url: URL, for scanner: ScannerDiscovery.Scanner) async throws -> URL {
        guard scanner.type.hasPrefix("_uscans."), let plain = discovery.plainTwin(of: scanner) else { return url }
        do {
            _ = try await ESCLClient(baseURL: url, requestTimeout: Self.identityCheckTimeout, scannerID: scanner.id).capabilities()
            return url
        } catch ESCLError.tlsUnavailable {
            return try await discovery.resolve(plain)
        } catch {
            return url
        }
    }

    private func cachedBaseURL() -> URL? {
        // The demo scanner has a fixed address and nothing to look up.
        if isDemo { return DemoScanner.baseURL }
        if let resolvedBaseURL {
            let scanner = discovery.scanner(matching: selectedScannerID)
            // A secure announcement may have fallen back to plain HTTP (see reachableURL); both are valid for it.
            let schemes = scanner?.type.hasPrefix("_uscans.") == true ? ["https", "http"] : ["http"]
            if !isManual, scanner != nil, !schemes.contains(resolvedBaseURL.scheme ?? "") {
                forgetScanner()
            } else {
                return resolvedBaseURL
            }
        }
        return nil
    }

    private func forgetScanner() {
        generation += 1
        mismatchedScannerID = nil
        capabilities = nil
        // The previous scanner's resolution list must not stay offered for the next one.
        resolutions = ScannerCapabilities.fallback.platenResolutions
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
        do {
            let url = try await baseURL()
            return .found(url, scannerID: trustID, makeAndModel: capabilities?.url == url ? capabilities?.caps.makeAndModel : nil)
        } catch ESCLError.identityChanged {
            return .identityChanged
        } catch {}
        let selected = isManual || discovery.scanner(matching: selectedScannerID) != nil
        return selected ? .offline : .noScanner
    }

    /// Where the selected scanner answered last time, kept per scanner id so another scanner never inherits it.
    private func lastKnownScanner(for scannerID: String?) -> RememberedScanner? {
        guard let id = scannerID, let stored = defaults.string(for: .lastScannerURL),
              let scanner = RememberedScanner(stored: stored), scanner.id == id else { return nil }
        return scanner
    }

    private func rememberURL(_ url: URL, for scannerID: String?, caps: ScannerCapabilities) {
        guard !isManual, !isDemo, let id = scannerID else { return }
        if mismatchedScannerID == id { mismatchedScannerID = nil }
        defaults.set(RememberedScanner(id: id, url: url, capabilities: caps).stored, for: .lastScannerURL)
    }

    private func verifiedURL(_ scanner: RememberedScanner, generation started: Int) async throws -> URL {
        let caps: ScannerCapabilities
        do {
            caps = try await ESCLClient(
                baseURL: scanner.url, requestTimeout: Self.identityCheckTimeout, scannerID: scanner.id
            ).capabilities()
        } catch {
            guard started == generation else { return try await baseURL() }
            throw error
        }
        guard started == generation else { return try await baseURL() }
        guard scanner.matches(caps) else {
            defaults.set(nil, for: .lastScannerURL)
            mismatchedScannerID = scanner.id
            throw ESCLError.identityChanged
        }
        capabilities = (scanner.url, caps)
        rememberURL(scanner.url, for: scanner.id, caps: caps)
        resolvedBaseURL = scanner.url
        return scanner.url
    }

    private func watchConnection() {
        // A discovered scanner may have come back under a new address; look it up again.
        guard let since = printer.unreachableSince, !isManual else { return }
        if Date.now.timeIntervalSince(since) > Self.reresolveDelay { resolvedBaseURL = nil }
    }
}
