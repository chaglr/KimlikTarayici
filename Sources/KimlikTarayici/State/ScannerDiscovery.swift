import Foundation
import Network

/// Browses the local network for AirScan (eSCL) scanners and resolves them to an HTTP base URL.
@MainActor
@Observable
final class ScannerDiscovery {
    struct Scanner: Identifiable, Hashable, Sendable {
        let name: String
        let endpoint: NWEndpoint
        let resourcePath: String
        var id: String { name }
    }

    private(set) var scanners: [Scanner] = []
    private var browser: NWBrowser?

    func start() {
        guard browser == nil else { return }
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: "_uscan._tcp", domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { results, _ in
            let found = results.compactMap(Self.scanner(from:)).sorted { $0.name < $1.name }
            MainActor.assumeIsolated { self.scanners = found }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    /// Opens a short IPv4 TCP connection to learn the scanner's address, then builds the eSCL root URL.
    func resolve(_ scanner: Scanner) async throws -> URL {
        let parameters = NWParameters.tcp
        (parameters.defaultProtocolStack.internetProtocol as? NWProtocolIP.Options)?.version = .v4
        let connection = NWConnection(to: scanner.endpoint, using: parameters)
        defer { connection.cancel() }
        let hostPort: String = try await withCheckedThrowingContinuation { continuation in
            let once = ResumeOnce(continuation)
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if case .hostPort(let host, let port) = connection.currentPath?.remoteEndpoint {
                        once.resume(.success("\(Self.hostString(host)):\(port.rawValue)"))
                    } else {
                        once.resume(.failure(URLError(.cannotFindHost)))
                    }
                case .failed(let error), .waiting(let error):
                    once.resume(.failure(error))
                default:
                    break
                }
            }
            connection.start(queue: .main)
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { once.resume(.failure(URLError(.timedOut))) }
        }
        guard let url = URL(string: "http://\(hostPort)/\(scanner.resourcePath)") else { throw URLError(.badURL) }
        return url
    }

    /// Accepts `192.168.0.10`, `192.168.0.10:8080` or a full URL typed by the user.
    static func manualURL(_ text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("http") { return URL(string: trimmed.hasSuffix("eSCL") ? trimmed : trimmed + "/eSCL") }
        let hostPort = trimmed.contains(":") ? trimmed : trimmed + ":8080"
        return URL(string: "http://\(hostPort)/eSCL")
    }

    private nonisolated static func scanner(from result: NWBrowser.Result) -> Scanner? {
        guard case .service(let name, _, _, _) = result.endpoint else { return nil }
        var path = "eSCL"
        if case .bonjour(let txt) = result.metadata, let rs = txt["rs"], !rs.isEmpty {
            path = rs.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        return Scanner(name: name, endpoint: result.endpoint, resourcePath: path)
    }

    private nonisolated static func hostString(_ host: NWEndpoint.Host) -> String {
        switch host {
        case .ipv4(let address): "\(address)".components(separatedBy: "%").first ?? "\(address)"
        case .ipv6(let address): "[\(address)]"
        case .name(let name, _): name
        @unknown default: "\(host)"
        }
    }
}

/// Guards a continuation that several callbacks may race to resume.
private final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private var continuation: CheckedContinuation<T, any Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<T, any Error>) { self.continuation = continuation }

    func resume(_ result: Result<T, any Error>) {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
    }
}
