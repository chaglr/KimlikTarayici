import CoreGraphics
import Foundation
import ImageIO

public enum ESCLError: LocalizedError {
    case unreachable(String)
    case busy
    case rejected(Int)
    case missingJob
    case invalidResponse
    case noDocument
    case timedOut
    /// The scanner answered with more data than any legitimate reply of that kind. Reuses the invalid-response message.
    case responseTooLarge
    /// The job request may or may not have reached the scanner (connection lost); not retried to avoid a duplicate scan.
    case indeterminateJob(String)
    /// The scanner delivered a cut-off image (connection dropped mid-transfer). Reuses the invalid-response message.
    case incompleteDocument

    public var errorDescription: String? {
        switch self {
        case .unreachable(let detail): loc("""
            Could not connect to the scanner. Is the printer on and on the same network as the Mac? (\(detail))
            """)
        case .indeterminateJob(let detail): loc("""
            Could not connect to the scanner. Is the printer on and on the same network as the Mac? (\(detail))
            """)
        case .busy: loc("The scanner is busy. If another job is running on the printer, wait for it to finish.")
        case .rejected(let code): loc("The scanner rejected the request (HTTP \(code)).")
        case .missingJob: loc("The scanner did not start the scan job.")
        case .invalidResponse, .incompleteDocument, .responseTooLarge: loc("The scanner sent an invalid response.")
        case .noDocument: loc("The scanner sent no image. Check that the lid is closed and the glass is not empty.")
        case .timedOut: loc("The scan timed out.")
        }
    }
}

/// Minimal eSCL (AirScan) client: talks HTTP straight to the printer, no driver needed.
public struct ESCLClient: Sendable {
    /// Root of the eSCL service, e.g. `http://192.168.1.20:8080/eSCL`.
    public let baseURL: URL
    private let requestTimeout: TimeInterval
    private let session: URLSession
    private let sleep: @Sendable (Duration) async throws -> Void

    /// How long POST /ScanJobs keeps retrying while the scanner says it is busy.
    static let busyBudget = 60.0
    /// How often a POST /ScanJobs lost in transit is resent while the scanner proves it is idle with no job.
    static let lostPostRetries = 2
    /// How long a 404 on NextDocument right after job creation counts as "not ready yet".
    static let notReadyGrace = 5.0
    /// Largest accepted XML/text reply (status, capabilities, job creation).
    static let maxXMLBytes = 1_000_000
    /// Largest accepted scan image (a 200 MP bitmap is the decoder's own ceiling).
    static let maxImageBytes = 200_000_000
    /// Smallest scan region edge (5 mm in 1/300 inch); anything smaller scans the whole glass.
    static let minimumRegionUnits = 5.0 / Units.millimetresPerInch * Units.esclUnitsPerInch

    /// One session for every client: clients are created freely (the printer monitor makes one every few
    /// seconds) and each `URLSession` would otherwise hold on to its resources. Timeouts are per request.
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// `requestTimeout` is how long a request may sit without data (`stallTimeout` for scans), while a
    /// status check should give up within seconds.
    public init(baseURL: URL, requestTimeout: TimeInterval = stallTimeout) {
        self.init(baseURL: baseURL, requestTimeout: requestTimeout, session: Self.sharedSession) { try await Task.sleep(for: $0) }
    }

    /// Test seam: custom session (URLProtocol stub) and sleeper (no real waiting).
    init(
        baseURL: URL, requestTimeout: TimeInterval = stallTimeout, session: URLSession,
        sleep: @escaping @Sendable (Duration) async throws -> Void
    ) {
        self.baseURL = baseURL
        self.requestTimeout = requestTimeout
        self.session = session
        self.sleep = sleep
    }

    /// The printer's own web page (HP Embedded Web Server), e.g. `http://192.168.1.20/`.
    public static func webPageURL(for baseURL: URL) -> URL? {
        var parts = URLComponents()
        parts.scheme = "http"
        parts.host = baseURL.host()
        parts.path = "/"
        return parts.url
    }

    public var webPageURL: URL? { Self.webPageURL(for: baseURL) }

    public func status() async throws -> ScannerState {
        try await statusReport().state
    }

    /// Full ScannerStatus, including the feeder state.
    public func statusReport() async throws -> ScannerStatus {
        let (data, response) = try await send(URLRequest(url: baseURL.appending(path: "ScannerStatus")), limit: Self.maxXMLBytes)
        guard response.statusCode == 200 else { throw ESCLError.rejected(response.statusCode) }
        return ScannerStatus(xml: String(bytes: data, encoding: .utf8) ?? "")
    }

    /// Tells the scanner to drop a job, e.g. after the user cancelled. Errors are ignored.
    public func cancelJob(_ jobURL: URL) async {
        var request = URLRequest(url: jobURL)
        request.httpMethod = "DELETE"
        do {
            _ = try await send(request, limit: Self.maxXMLBytes)
        } catch {
            Log.scanner.debug("Cancelling the job failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    public func capabilities() async throws -> ScannerCapabilities {
        let (data, response) = try await send(URLRequest(url: baseURL.appending(path: "ScannerCapabilities")), limit: Self.maxXMLBytes)
        guard response.statusCode == 200 else { throw ESCLError.rejected(response.statusCode) }
        return ScannerCapabilities(xml: String(bytes: data, encoding: .utf8) ?? "")
    }

    /// Scans the glass and returns JPEG data. `region` is in 1/300 inch from the top-left corner;
    /// nil (or a region under 5 mm) scans the whole A4 area. `onBusy` is called with the seconds
    /// waited so far each time the scanner reports busy (409/503) and the request is about to be retried.
    public func scanPlaten(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil,
        isPreview: Bool = false, intent: ScanIntent = .automatic, onBusy: (@Sendable (Int) -> Void)? = nil
    ) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: "ScanJobs"))
        request.httpMethod = "POST"
        request.setValue("text/xml", forHTTPHeaderField: "Content-Type")
        let settings = Self.jobXML(
            dpi: dpi, color: color, capabilities: capabilities, region: region, isPreview: isPreview, intent: intent
        )
        request.httpBody = Data(settings.utf8)

        let jobURL = try await createJob(request, onBusy: onBusy)
        do {
            let (data, response) = try await nextDocument(of: jobURL)
            try Self.validate(data, response: response)
            return data
        } catch {
            // Free the scanner on an unstructured task (it does not inherit this task's cancellation) and
            // wait for it, so a finished scan call means the job is gone, e.g. when the app quits.
            let client = ESCLClient(baseURL: baseURL, requestTimeout: Self.cleanupTimeout, session: session, sleep: sleep)
            Log.scanner.debug("Scan failed, deleting job: \(error.localizedDescription, privacy: .public)")
            await Task { await client.cancelJob(jobURL) }.value
            throw error
        }
    }

    private func createJob(_ request: URLRequest, onBusy: (@Sendable (Int) -> Void)?) async throws -> URL {
        var waited = 0.0
        var attempt = 0
        var lostPosts = 0
        while true {
            try Task.checkCancellation()
            let response: HTTPURLResponse
            do {
                (_, response) = try await send(request, limit: Self.maxXMLBytes)
            } catch ESCLError.unreachable(let detail) {
                // The POST may have reached the scanner before the connection dropped; a blind retry could
                // start a second scan. Retry only when the status proves the scanner is idle with no job.
                lostPosts += 1
                guard lostPosts <= Self.lostPostRetries, await scannerIsProvablyIdle() else { throw ESCLError.indeterminateJob(detail) }
                Log.scanner.debug("Job request lost, scanner idle; retrying")
                try await sleep(Self.retryPause)
                continue
            }
            switch response.statusCode {
            case 201:
                guard let location = response.value(forHTTPHeaderField: "Location"),
                      let url = Self.resolveJobURL(location: location, baseURL: baseURL)
                else { throw ESCLError.missingJob }
                return url
            case 409, 503:
                let hinted = response.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                let delay = hinted.map { min(max($0, Self.minRetryHint), Self.maxRetryHint) } ?? min(Double(attempt + 1), Self.maxBusyWait)
                guard waited + delay <= Self.busyBudget else { throw ESCLError.busy }
                waited += delay
                attempt += 1
                onBusy?(Int(waited.rounded()))
                try await sleep(.seconds(delay))
            default:
                throw ESCLError.rejected(response.statusCode)
            }
        }
    }

    private func scannerIsProvablyIdle() async -> Bool {
        guard let status = try? await statusReport() else { return false }
        return status.state == .idle && status.jobURIs.isEmpty
    }

    /// Resolves a `Location` header: relative values against the service root (with a trailing slash),
    /// absolute paths as-is, and URLs naming another scheme/host/port are rebuilt on the printer's own origin.
    static func resolveJobURL(location: String, baseURL: URL) -> URL? {
        guard let base = URLComponents(url: baseURL, resolvingAgainstBaseURL: false),
              let given = URLComponents(string: location.trimmingCharacters(in: .whitespacesAndNewlines))
        else { return nil }
        var path = given.percentEncodedPath
        if given.scheme == nil, given.host == nil, !path.hasPrefix("/") {
            let root = base.percentEncodedPath.hasSuffix("/") ? base.percentEncodedPath : base.percentEncodedPath + "/"
            path = root + path
        }
        guard !path.isEmpty else { return nil }
        var result = base
        result.percentEncodedPath = path
        result.percentEncodedQuery = nil
        result.fragment = nil
        return result.url
    }

    private func nextDocument(of jobURL: URL) async throws -> (Data, HTTPURLResponse) {
        let documentURL = jobURL.appending(path: "NextDocument")
        var waited = 0.0
        for attempt in 0..<Self.maxDocumentPolls {
            try Task.checkCancellation()
            let (data, response) = try await send(URLRequest(url: documentURL), limit: Self.maxImageBytes)
            let delay: Double
            switch response.statusCode {
            case 200 where !data.isEmpty: return (data, response)
            case 200: delay = min(Self.emptyPollDelay * Double(1 << min(attempt, Self.maxEmptyPollDoublings)), Self.maxEmptyPollWait)
            case 503: delay = Self.documentRetryDelay
            case 404 where waited < Self.notReadyGrace: delay = Self.documentRetryDelay
            case 404, 410: throw ESCLError.noDocument
            default: throw ESCLError.rejected(response.statusCode)
            }
            waited += delay
            try await sleep(.seconds(delay))
        }
        throw ESCLError.timedOut
    }

    /// Rejects cut-off transfers: Content-Length mismatch, missing JPEG end marker, or an incomplete decode.
    static func validate(_ data: Data, response: HTTPURLResponse) throws {
        if response.value(forHTTPHeaderField: "Content-Encoding") == nil,
           let length = response.value(forHTTPHeaderField: "Content-Length").flatMap({ Int($0) }), length != data.count {
            throw ESCLError.incompleteDocument
        }
        let type = response.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        let isJPEG = type.contains("image/jpeg") || (type.isEmpty && data.starts(with: [0xFF, 0xD8]))
        guard isJPEG || type.hasPrefix("image/") else { return }
        if isJPEG {
            // Some firmware pads the file with zero bytes after EOI.
            let end = data.lastIndex(where: { $0 != 0 }).map { data.index(after: $0) } ?? data.startIndex
            guard end - data.startIndex >= 2, data[end - 2] == 0xFF, data[end - 1] == 0xD9 else { throw ESCLError.incompleteDocument }
        }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
        else { throw ESCLError.incompleteDocument }
    }

    /// Converts a pixel rectangle of a scan at `dpi` into an eSCL region (1/300 inch),
    /// grown by `paddingMillimetres` so the card edge is never clipped.
    public static func region(
        forPixelRect rect: CGRect, dpi: Double, paddingMillimetres: Double = ScanTuning.scanRegionPaddingMillimetres
    ) -> CGRect {
        let factor = Units.esclUnitsPerInch / dpi
        let pad = paddingMillimetres / Units.millimetresPerInch * Units.esclUnitsPerInch
        return CGRect(x: rect.minX * factor, y: rect.minY * factor, width: rect.width * factor, height: rect.height * factor)
            .insetBy(dx: -pad, dy: -pad)
    }

    /// The area to scan, in 1/300 inch: the requested region clipped to the glass, or the whole glass
    /// when there is no region or it overlaps the glass by less than 5 mm in either direction.
    static func scanArea(region: CGRect?, capabilities: ScannerCapabilities) -> CGRect {
        let glass = CGRect(
            x: 0, y: 0,
            width: min(Glass.a4WidthUnits, capabilities.maxWidth), height: min(Glass.a4HeightUnits, capabilities.maxHeight)
        )
        guard let region else { return glass }
        let area = region.intersection(glass)
        guard !area.isNull, area.width >= minimumRegionUnits, area.height >= minimumRegionUnits else { return glass }
        return area
    }

    /// One request with a single retry for a dropped connection (GET/DELETE also for timeouts). A POST is
    /// never retried here: after a lost connection it is unknown whether the scanner acted on it.
    /// The body is read incrementally and the request fails with `responseTooLarge` once it exceeds `limit`.
    private func send(_ request: URLRequest, limit: Int) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.timeoutInterval = requestTimeout
        let isPost = request.httpMethod == "POST"
        var retried = false
        while true {
            do {
                return try await receive(request, limit: limit)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch let error as URLError {
                let transient = !isPost && (error.code == .networkConnectionLost || error.code == .timedOut)
                guard transient, !retried else { throw ESCLError.unreachable(error.localizedDescription) }
                retried = true
                Log.scanner.debug("Retrying after \(error.localizedDescription, privacy: .public)")
                try await sleep(Self.retryPause)
            }
        }
    }

    private func receive(_ request: URLRequest, limit: Int) async throws -> (Data, HTTPURLResponse) {
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else { throw ESCLError.invalidResponse }
        if http.expectedContentLength > Int64(limit) { throw ESCLError.responseTooLarge }
        var data = Data()
        if http.expectedContentLength > 0 { data.reserveCapacity(Int(http.expectedContentLength)) }
        var chunk: [UInt8] = []
        chunk.reserveCapacity(Self.chunkSize)
        for try await byte in bytes {
            chunk.append(byte)
            guard chunk.count == Self.chunkSize else { continue }
            data.append(contentsOf: chunk)
            chunk.removeAll(keepingCapacity: true)
            // Leaving the loop cancels the transfer.
            if data.count > limit { throw ESCLError.responseTooLarge }
        }
        data.append(contentsOf: chunk)
        if data.count > limit { throw ESCLError.responseTooLarge }
        return (data, http)
    }

    private static let chunkSize = 64 * 1024
}

extension ESCLClient {
    static let previewIntent = "Preview"

    /// `isPreview` asks for the scanner's quick preview mode (`scan:Intent` Preview), otherwise `intent` is
    /// sent; either only when the scanner offers it.
    static func jobXML(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil, isPreview: Bool = false,
        intent: ScanIntent = .automatic
    ) -> String {
        // A4 portrait by default, always clipped to the glass.
        let area = scanArea(region: region, capabilities: capabilities).integral
        let requested = isPreview ? previewIntent : intent.esclValue
        let intent = requested.flatMap { capabilities.intents.contains($0) ? "\n  <scan:Intent>\($0)</scan:Intent>" : nil } ?? ""
        let (x, y, width, height) = (Int(area.minX), Int(area.minY), Int(area.width), Int(area.height))
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <scan:ScanSettings xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
        xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
          <pwg:Version>\(capabilities.version)</pwg:Version>
          <pwg:ScanRegions>
            <pwg:ScanRegion>
              <pwg:ContentRegionUnits>escl:ThreeHundredthsOfInches</pwg:ContentRegionUnits>
              <pwg:XOffset>\(x)</pwg:XOffset>
              <pwg:YOffset>\(y)</pwg:YOffset>
              <pwg:Width>\(width)</pwg:Width>
              <pwg:Height>\(height)</pwg:Height>
            </pwg:ScanRegion>
          </pwg:ScanRegions>
          <pwg:InputSource>Platen</pwg:InputSource>
          <scan:ColorMode>\(color.rawValue)</scan:ColorMode>
          <scan:XResolution>\(dpi)</scan:XResolution>
          <scan:YResolution>\(dpi)</scan:YResolution>
          <pwg:DocumentFormat>image/jpeg</pwg:DocumentFormat>\(intent)
        </scan:ScanSettings>
        """
    }
    /// How long a scan request may sit without any data before it counts as stalled.
    public static let stallTimeout: TimeInterval = 90

    /// Request timeout for deleting a failed job; cleanup must not hold up the error for long.
    static let cleanupTimeout: TimeInterval = 5
    /// Pause before resending a request after a dropped connection.
    static let retryPause = Duration.milliseconds(300)
    /// Bounds in seconds for a busy scanner's `Retry-After` hint.
    static let minRetryHint = 1.0
    static let maxRetryHint = 30.0
    /// Longest wait in seconds between busy retries when the scanner gives no hint (it grows by 1 s per attempt).
    static let maxBusyWait = 5.0
    /// Most NextDocument requests per job before the scan counts as timed out.
    static let maxDocumentPolls = 120
    /// First wait in seconds after an empty NextDocument reply; it doubles up to `maxEmptyPollDoublings` times.
    static let emptyPollDelay = 0.25
    static let maxEmptyPollDoublings = 4
    /// Longest wait in seconds between NextDocument requests after empty replies.
    static let maxEmptyPollWait = 2.0
    /// Wait in seconds after a NextDocument reply saying the scanner is busy or the page is not ready yet.
    static let documentRetryDelay = 1.0
}
