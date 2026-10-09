import Foundation
import KimlikCore
import SwiftUI

/// Asks the scanner for its status every few seconds so the window always shows whether it can be reached.
@MainActor
@Observable
final class PrinterMonitor {
    enum Health: Equatable {
        case searching, ready, busy, unreachable, problem

        var title: String {
            switch self {
            case .searching: loc("Aranıyor")
            case .ready: loc("Hazır")
            case .busy: loc("Meşgul")
            case .unreachable: loc("Ulaşılamıyor")
            case .problem: loc("Sorun var")
            }
        }

        var color: Color {
            switch self {
            case .searching: .gray
            case .ready: .green
            case .busy: .yellow
            case .unreachable: .red
            case .problem: .orange
            }
        }

        var detail: String {
            switch self {
            case .searching: loc("Ağda AirScan tarayıcı aranıyor.")
            case .ready: loc("Tarayıcı ağda ve taramaya hazır.")
            case .busy: loc("Tarayıcı şu an bir işle meşgul (tarama, kopya ya da baskı).")
            case .unreachable: loc("Tarayıcı yanıt vermiyor. Uyku modunda olabilir ya da Wi-Fi bağlantısı kopmuş olabilir.")
            case .problem: loc("Tarayıcı durdu ya da hata bildiriyor; yazıcının ekranına bakın.")
            }
        }
    }

    private(set) var health = Health.searching
    private(set) var lastChecked: Date?
    /// Since when the scanner has stopped answering; nil while it answers.
    private(set) var unreachableSince: Date?
    private(set) var baseURL: URL?

    var host: String? { baseURL?.host() }
    var webPage: URL? { baseURL.flatMap { ESCLClient(baseURL: $0).webPageURL } }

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
