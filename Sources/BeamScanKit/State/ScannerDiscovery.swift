import dnssd
import Foundation
import BeamScanCore
import Network

/// Browses the local network for AirScan (eSCL) scanners and resolves them to an HTTP base URL.
///
/// Resolution asks DNS-SD for the service's host and port (and the IPv4 address of that host) without
/// connecting to the scanner, so a printer in deep sleep, whose Bonjour sleep proxy still answers, resolves
/// fine; the first eSCL request then wakes it.
@MainActor
@Observable
final class ScannerDiscovery {
    struct Scanner: Identifiable, Hashable, Sendable {
        /// TXT `UUID` when announced, else the service name; see `ScannerService.identifier`.
        let id: String
        let name: String
        let type: String
        let domain: String
        let resourcePath: String
    }

    private(set) var scanners: [Scanner] = []
    /// Set when browsing fails, e.g. because Local Network access was denied; shown in the status details.
    private(set) var problem: String?
    private var browsers: [String: NWBrowser] = [:]
    private var resultsByType: [String: [Scanner]] = [:]

    /// How long resolving may take before the scan reports the scanner as unreachable.
    static let resolveTimeout = Duration.seconds(6)
    /// How long to wait for the numeric IPv4 address before falling back to the `.local` host name.
    static let ipv4LookupTimeout = Duration.seconds(2)

    func start() {
        for type in ["_uscan._tcp", "_uscans._tcp"] where browsers[type] == nil {
            let browser = NWBrowser(for: .bonjourWithTXTRecord(type: type, domain: nil), using: .tcp)
            browser.browseResultsChangedHandler = { results, _ in
                MainActor.assumeIsolated {
                    self.resultsByType[type] = results.compactMap(Self.scanner(from:))
                    self.updateScanners()
                }
            }
            browser.stateUpdateHandler = { state in
                MainActor.assumeIsolated { self.browserChanged(state, type: type) }
            }
            browsers[type] = browser
            browser.start(queue: .main)
        }
    }

    /// Stops browsing; the browsers hold this object, so a short-lived discovery must call it.
    func stop() {
        for browser in browsers.values { browser.cancel() }
        browsers = [:]
    }

    /// The scanner a remembered selection refers to, also after its instance name changed.
    func scanner(matching stored: String?) -> Scanner? {
        guard let stored else { return nil }
        let id = ScannerService.match(stored: stored, in: scanners.map { ($0.id, $0.name) })
        return scanners.first { $0.id == id }
    }

    /// Host and port from DNS-SD (no connection to the scanner); the numeric IPv4 address when it can be
    /// looked up quickly, else the `.local` host name.
    func resolve(_ scanner: Scanner) async throws -> URL {
        let service = try await DNSSD.resolve(
            name: scanner.name, type: scanner.type, domain: scanner.domain, timeout: Self.resolveTimeout
        )
        let path = service.txt.isEmpty ? scanner.resourcePath : ScannerService.resourcePath(txt: service.txt)
        let ipv4 = try? await DNSSD.ipv4Address(of: service.host, interface: service.interface, timeout: Self.ipv4LookupTimeout)
        let host = ipv4 ?? service.host
        // The device announces this address: scan data goes only to a local-network host.
        guard ScannerTLS.isPrivateHost(host) else { throw URLError(.cannotConnectToHost) }
        guard let url = ScannerService.baseURL(host: host, port: service.port, resourcePath: path, serviceType: scanner.type)
        else { throw URLError(.badURL) }
        return url
    }

    /// Accepts `192.168.0.10`, `192.168.0.10:8080`, `[fe80::1]` or a full http(s) URL typed by the user.
    static func manualURL(_ text: String) -> URL? {
        ScannerService.manualBaseURL(text)
    }

    nonisolated static var permissionMessage: String { PlatformText.localNetworkDenied }

    /// One entry per printer. An HTTPS announcement wins over the plain HTTP one with the same id.
    nonisolated static func preferred(_ byType: [String: [Scanner]]) -> [Scanner] {
        var unique: [String: Scanner] = [:]
        for serviceType in ["_uscans._tcp", "_uscan._tcp"] {
            for scanner in byType[serviceType] ?? [] where unique[scanner.id] == nil {
                unique[scanner.id] = scanner
            }
        }
        return unique.values.sorted { $0.name < $1.name }
    }

    /// The plain HTTP announcement of the same printer, the fallback when its HTTPS connection cannot be set up.
    func plainTwin(of scanner: Scanner) -> Scanner? {
        resultsByType["_uscan._tcp"]?.first { $0.id == scanner.id }
    }

    private func updateScanners() {
        scanners = Self.preferred(resultsByType)
    }

    private func browserChanged(_ state: NWBrowser.State, type: String) {
        switch state {
        case .ready:
            problem = nil
        case .waiting(let error):
            problem = Self.isPolicyDenied(error) ? Self.permissionMessage : nil
        case .failed(let error):
            // The system ends the search when the iPhone app goes to the background (DefunctConnection); its raw
            // text meant nothing to anyone, so say what happens and start again.
            problem = Self.isPolicyDenied(error) ? Self.permissionMessage : loc("The search for scanners stopped. Trying again…")
            browsers[type]?.cancel()
            browsers[type] = nil
            resultsByType[type] = nil
            updateScanners()
            guard !Self.isPolicyDenied(error) else { return }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                self?.start()
            }
        default:
            break
        }
    }

    private nonisolated static func isPolicyDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error { return code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied) }
        return false
    }

    private nonisolated static func scanner(from result: NWBrowser.Result) -> Scanner? {
        guard case .service(let name, let type, let domain, _) = result.endpoint else { return nil }
        var txt: [String: String] = [:]
        if case .bonjour(let record) = result.metadata {
            for (key, value) in record.dictionary { txt[key.lowercased()] = value }
        }
        return Scanner(
            id: ScannerService.identifier(txt: txt, name: name), name: name, type: type,
            domain: domain.isEmpty ? "local." : domain, resourcePath: ScannerService.resourcePath(txt: txt)
        )
    }
}
