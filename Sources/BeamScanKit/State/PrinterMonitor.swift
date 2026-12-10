import Foundation
import BeamScanCore

/// Asks the scanner for its status every few seconds so the window always shows whether it can be reached.
@MainActor
@Observable
final class PrinterMonitor {
    enum Health: Equatable {
        case searching, ready, busy, unreachable, problem, untrusted, identityChanged

        var title: String {
            switch self {
            case .searching: loc("Searching")
            case .ready: loc("Ready")
            case .busy: loc("Busy")
            case .unreachable: loc("Unreachable")
            case .problem: loc("Problem")
            case .untrusted: loc("Certificate Changed")
            case .identityChanged: loc("Different Device")
            }
        }

        var detail: String {
            switch self {
            case .searching: loc("Searching the network for an AirScan scanner.")
            case .ready: loc("The scanner is on the network and ready to scan.")
            case .busy: loc("The scanner is busy with a job (scan, copy or print).")
            case .unreachable: loc("""
                The scanner is not responding. It may have switched itself off or gone to sleep (press its power button), \
                or its Wi-Fi connection may have dropped.
                """)
            case .problem: loc("The scanner has stopped or reports an error; check the printer's display.")
            case .untrusted: loc("""
                The scanner's certificate has changed, so the connection was blocked. \
                If you trust the scanner, forget its saved certificate in Settings.
                """)
            case .identityChanged: ESCLError.identityChanged.localizedDescription
            }
        }
    }

    private(set) var health = Health.searching
    private(set) var deviceInfo: PrinterDetails?
    private(set) var lastChecked: Date?
    /// Since when the scanner has stopped answering; nil while it answers.
    private(set) var unreachableSince: Date?
    private(set) var baseURL: URL?
    /// The scanner's make and model, from its capabilities once they are known.
    private var makeAndModel: String?
    /// Called when the scanner stops answering (not again until it has answered in between).
    var onUnreachable: (@MainActor () -> Void)?
    /// Called when the scanner is ready again after being unreachable for at least `backOnlineThreshold`.
    var onBackOnline: (@MainActor () -> Void)?

    var host: String? { baseURL?.host() }
    var webPage: URL? { baseURL.flatMap { ESCLClient.webPageURL(for: $0) } }

    /// Outcome of looking up the scanner's address before a status check.
    enum Lookup {
        /// No scanner selected or found on the network yet.
        case noScanner
        /// A scanner is selected but its address cannot be resolved: it is offline.
        case offline
        /// A different device answers at the selected scanner's saved address.
        case identityChanged
        /// `makeAndModel` from the scanner's capabilities, nil until they are known: only a known HP is asked over LEDM.
        case found(URL, scannerID: String, makeAndModel: String? = nil)
    }

    /// Seconds between checks while a scan is pending or just finished, otherwise, and the longest backoff.
    static let activeInterval = 4.0
    static let idleInterval = 20.0
    static let maxInterval = 60.0
    /// How long after a scan the quick interval stays.
    static let boostDuration = 30.0
    /// Request timeout for a status check; a printer that answers at all does so within this.
    static let statusTimeout: TimeInterval = 3
    /// Slice of the wait between checks after which a wake-up or pause change is noticed.
    static let wakeCheckSlice = Duration.milliseconds(500)
    /// Outage after which a scanner answering again is announced; shorter blips stay quiet.
    static let backOnlineThreshold: TimeInterval = 30

    /// Polling stops while a scan runs (the scan itself is the liveness check) or the app is in the background.
    var isPaused = false {
        didSet { if oldValue, !isPaused { wake() } }
    }
    /// The app is in the background: no polling until it is active again.
    var isInactive = false {
        didSet { if oldValue, !isInactive { wake() } }
    }
    private var boostUntil = Date.distantPast
    private var failures = 0
    private var wakeRequested = false
    /// Bumped by `reset`: a check that started before it must not change the state of the new scanner.
    private var epoch = 0
    private var task: Task<Void, Never>?
    private var detailsTask: Task<Void, Never>?
    private var detailsChecked: Date?
    private var detailsGeneration = UUID()
    static let detailsInterval: TimeInterval = 60

    /// Seconds to wait before the next check.
    static func interval(boosted: Bool, failures: Int) -> Double {
        let base = boosted ? activeInterval : idleInterval
        guard failures > 0 else { return base }
        return min(base * pow(2, Double(failures)), maxInterval)
    }

    /// A scan is about to run or has just finished: check often for a while.
    func boost() {
        boostUntil = Date.now.addingTimeInterval(Self.boostDuration)
        wake()
    }

    /// Checks again right away instead of waiting out the interval.
    func wake() { wakeRequested = true }

    /// `resolve` looks up the scanner before each check; `onTick` runs after every check.
    func start(resolve: @escaping @MainActor () async -> Lookup, onTick: @escaping @MainActor () -> Void) {
        task?.cancel()
        wakeRequested = false
        task = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                // Cleared before the check, so a wake-up requested during it still shortens the wait.
                wakeRequested = false
                if !isPaused, !isInactive {
                    await check(resolve: resolve)
                    onTick()
                }
                let wait = Self.interval(boosted: Date.now < boostUntil, failures: failures)
                let deadline = Date.now.addingTimeInterval(wait)
                // Short slices so a wake-up or a pause change takes effect quickly.
                while Date.now < deadline, !wakeRequested, !Task.isCancelled {
                    try? await Task.sleep(for: Self.wakeCheckSlice)
                }
            }
        }
    }

    /// Forget the current answer, e.g. after the user picked another scanner.
    func reset() {
        epoch += 1
        clearDetails()
        health = .searching
        unreachableSince = nil
        baseURL = nil
        failures = 0
        wake()
    }

    private func check(resolve: @MainActor () async -> Lookup) async {
        let epoch = self.epoch
        let lookup = await resolve()
        // Another scanner was picked while the lookup ran: its answer is about the old one.
        guard epoch == self.epoch else { return }
        switch lookup {
        case .noScanner:
            clearDetails()
            baseURL = nil
            health = .searching
        case .offline:
            markUnreachable()
        case .identityChanged:
            // Not an outage: something answers there, but it is not this scanner.
            clearDetails()
            baseURL = nil
            health = .identityChanged
            unreachableSince = nil
            failures = 0
            lastChecked = .now
        case .found(let url, let scannerID, let model):
            selectDetailsDevice(url)
            baseURL = url
            // The model arrives with the capabilities, after the first details: an HP is then asked over LEDM at once.
            if model != makeAndModel { detailsChecked = nil }
            makeAndModel = model
            await query(url, scannerID: scannerID, epoch: epoch)
        }
    }

    /// Asks the scanner for its status and records the answer, unless another scanner was picked meanwhile.
    private func query(_ url: URL, scannerID: String, epoch: Int) async {
        let wasNotAnswering = health == .unreachable || health == .searching
        let client = ESCLClient(baseURL: url, requestTimeout: Self.statusTimeout, scannerID: scannerID)
        do {
            let state = try await client.status()
            guard epoch == self.epoch else { return }
            health = Self.health(of: state)
            if health == .ready, let since = unreachableSince, Date.now.timeIntervalSince(since) >= Self.backOnlineThreshold {
                onBackOnline?()
            }
            unreachableSince = nil
            failures = 0
        } catch is CancellationError {
            return
        } catch ESCLError.certificateChanged {
            // Not an outage: the scanner answers, but with a certificate we must not trust.
            guard epoch == self.epoch else { return }
            health = .untrusted
            unreachableSince = nil
            failures = 0
        } catch ESCLError.busy, ESCLError.rejected(409), ESCLError.rejected(503) {
            // The printer answers but is occupied with a job (or warming up): busy, not unreachable.
            guard epoch == self.epoch else { return }
            health = .busy
            unreachableSince = nil
            failures = 0
        } catch {
            guard epoch == self.epoch else { return }
            markUnreachable()
            return
        }
        lastChecked = .now
        fetchDetails(for: url, recovered: wasNotAnswering)
    }

    private static func health(of state: ScannerState) -> Health {
        switch state {
        case .idle: .ready
        case .processing, .testing: .busy
        case .stopped, .down: .problem
        }
    }

    private func selectDetailsDevice(_ url: URL) {
        if baseURL != url { clearDetails() }
    }

    private func clearDetails() {
        detailsTask?.cancel()
        detailsTask = nil
        detailsChecked = nil
        deviceInfo = nil
        detailsGeneration = UUID()
    }

    private func fetchDetails(for url: URL, recovered: Bool) {
        // The demo scanner is not a printer: asking it for ink would send a request out for its made-up host.
        guard detailsTask == nil, url.host() != DemoScanner.host,
              recovered || detailsChecked.map({ Date.now.timeIntervalSince($0) >= Self.detailsInterval }) ?? true
        else { return }
        detailsChecked = .now
        let generation = detailsGeneration, model = makeAndModel
        detailsTask = Task { [weak self] in
            // HP LEDM first for an HP, IPP for other brands.
            let info = await PrinterDetails.fetch(scannerURL: url, makeAndModel: model)
            guard let self, !Task.isCancelled, detailsGeneration == generation, baseURL == url else { return }
            if health != .unreachable, health != .searching { deviceInfo = info }
            detailsTask = nil
        }
    }

    private func markUnreachable() {
        deviceInfo = nil
        health = .unreachable
        failures += 1
        if unreachableSince == nil {
            unreachableSince = .now
            onUnreachable?()
        }
        lastChecked = .now
    }
}
