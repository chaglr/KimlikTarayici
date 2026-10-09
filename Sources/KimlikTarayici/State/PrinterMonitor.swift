import Foundation
import KimlikCore

/// Asks the scanner for its status every few seconds so the window always shows whether it can be reached.
@MainActor
@Observable
final class PrinterMonitor {
    enum Health: Equatable {
        case searching, ready, busy, unreachable, problem

        var title: String {
            switch self {
            case .searching: loc("Searching")
            case .ready: loc("Ready")
            case .busy: loc("Busy")
            case .unreachable: loc("Unreachable")
            case .problem: loc("Problem")
            }
        }

        var detail: String {
            switch self {
            case .searching: loc("Searching the network for an AirScan scanner.")
            case .ready: loc("The scanner is on the network and ready to scan.")
            case .busy: loc("The scanner is busy with a job (scan, copy or print).")
            case .unreachable: loc("The scanner is not responding. It may be asleep, or its Wi-Fi connection may have dropped.")
            case .problem: loc("The scanner has stopped or reports an error; check the printer's display.")
            }
        }
    }

    private(set) var health = Health.searching
    private(set) var lastChecked: Date?
    /// Since when the scanner has stopped answering; nil while it answers.
    private(set) var unreachableSince: Date?
    private(set) var baseURL: URL?

    var host: String? { baseURL?.host() }
    var webPage: URL? { baseURL.flatMap { ESCLClient.webPageURL(for: $0) } }

    /// Outcome of looking up the scanner's address before a status check.
    enum Lookup {
        /// No scanner selected or found on the network yet.
        case noScanner
        /// A scanner is selected but its address cannot be resolved: it is offline.
        case offline
        case found(URL)
    }

    static let interval = Duration.seconds(4)
    private var task: Task<Void, Never>?

    /// `resolve` looks up the scanner before each check; `onTick` runs after every check.
    func start(resolve: @escaping @MainActor () async -> Lookup, onTick: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { [weak self] in
            while !Task.isCancelled {
                await self?.check(resolve: resolve)
                onTick()
                try? await Task.sleep(for: Self.interval)
            }
        }
    }

    /// Forget the current answer, e.g. after the user picked another scanner.
    func reset() {
        health = .searching
        unreachableSince = nil
        baseURL = nil
    }

    private func check(resolve: @MainActor () async -> Lookup) async {
        let url: URL
        switch await resolve() {
        case .noScanner:
            health = .searching
            return
        case .offline:
            markUnreachable()
            return
        case .found(let found):
            url = found
        }
        baseURL = url
        let client = ESCLClient(baseURL: url, requestTimeout: 3)
        do {
            let state = try await client.status()
            health = switch state {
            case .idle: .ready
            case .processing, .testing: .busy
            case .stopped, .down: .problem
            }
            unreachableSince = nil
        } catch is CancellationError {
            return
        } catch {
            markUnreachable()
            return
        }
        lastChecked = .now
    }

    private func markUnreachable() {
        health = .unreachable
        unreachableSince = unreachableSince ?? .now
        lastChecked = .now
    }
}
