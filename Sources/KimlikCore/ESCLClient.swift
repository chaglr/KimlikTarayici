import CoreGraphics
import Foundation
import ImageIO

public enum ScanColor: String, CaseIterable, Identifiable, Sendable {
    case color = "RGB24"
    case gray = "Grayscale8"

    public var id: Self { self }
    public var title: String { self == .color ? loc("Full Color") : loc("Gray") }
}

public struct ScannerCapabilities: Sendable, Equatable {
    public var version: String
    public var platenResolutions: [Int]
    /// Glass size in 1/300 inch.
    public var maxWidth: Int
    public var maxHeight: Int
    public var colorModes: [ScanColor]
    /// MIME types the platen can deliver, e.g. `image/jpeg`, `application/pdf`.
    public var documentFormats: [String]

    public static let fallback = ScannerCapabilities(
        version: "2.0", platenResolutions: [150, 200, 300, 600], maxWidth: Glass.a4WidthUnits, maxHeight: Glass.a4HeightUnits
    )

    /// The supported resolution closest to `dpi`; the fallback list when none is known.
    public func clampedDPI(_ dpi: Int) -> Int {
        let list = platenResolutions.isEmpty ? Self.fallback.platenResolutions : platenResolutions
        if list.contains(dpi) { return dpi }
        return list.min { abs($0 - dpi) < abs($1 - dpi) } ?? 300
    }

    /// Resolutions offered when a scanner only reports a continuous `ResolutionRange`.
    static let standardResolutions = [75, 100, 150, 200, 300, 400, 600, 1200]

    public init(
        version: String, platenResolutions: [Int], maxWidth: Int, maxHeight: Int,
        colorModes: [ScanColor] = ScanColor.allCases, documentFormats: [String] = ["image/jpeg"]
    ) {
        self.version = version
        self.platenResolutions = platenResolutions
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
        self.colorModes = colorModes
        self.documentFormats = documentFormats
    }

    public init(xml: String) {
        let root = ESCLXMLNode.parse(xml)
        let platen = root.firstDescendant("Platen").map { $0.firstDescendant("PlatenInputCaps") ?? $0 }
        let resolutions = platen.map(Self.resolutions(in:)) ?? []
        let modes = (platen?.descendants("ColorMode") ?? []).compactMap { ScanColor(rawValue: $0.value) }
        var formats: [String] = []
        for node in platen?.descendants("DocumentFormat") ?? [] + (platen?.descendants("DocumentFormatExt") ?? [])
        where !node.value.isEmpty && !formats.contains(node.value) { formats.append(node.value) }
        self.init(
            version: root.firstDescendant("Version").map(\.value).flatMap { $0.isEmpty ? nil : $0 } ?? Self.fallback.version,
            platenResolutions: resolutions.isEmpty ? Self.fallback.platenResolutions : resolutions,
            maxWidth: platen?.firstDescendant("MaxWidth").flatMap { Int($0.value) } ?? Self.fallback.maxWidth,
            maxHeight: platen?.firstDescendant("MaxHeight").flatMap { Int($0.value) } ?? Self.fallback.maxHeight,
            colorModes: modes.isEmpty ? ScanColor.allCases : Array(Set(modes)).sorted { $0.rawValue < $1.rawValue },
            documentFormats: formats.isEmpty ? ["image/jpeg"] : formats
        )
    }

    private static func resolutions(in platen: ESCLXMLNode) -> [Int] {
        var result = Set<Int>()
        for node in platen.descendants("XResolution") {
            if node.children.isEmpty {
                if let value = Int(node.value), value > 0 { result.insert(value) }
            } else if let low = node.firstDescendant("Min").flatMap({ Int($0.value) }),
                      let high = node.firstDescendant("Max").flatMap({ Int($0.value) }) {
                result.formUnion(derive(min: low, max: high, step: node.firstDescendant("Step").flatMap { Int($0.value) }))
            }
        }
        for range in platen.descendants("ResolutionRange") where range.firstDescendant("XResolution") == nil {
            if let low = range.firstDescendant("Min").flatMap({ Int($0.value) }),
               let high = range.firstDescendant("Max").flatMap({ Int($0.value) }) {
                result.formUnion(derive(min: low, max: high, step: range.firstDescendant("Step").flatMap { Int($0.value) }))
            }
        }
        return result.sorted()
    }

    /// Standard resolutions inside a continuous range, respecting its step.
    static func derive(min low: Int, max high: Int, step: Int?) -> [Int] {
        guard low > 0, high >= low else { return [] }
        let values = standardResolutions.filter { value in
            value >= low && value <= high && (step.map { $0 <= 1 || (value - low) % $0 == 0 } ?? true)
        }
        return values.isEmpty ? Array(Set([low, high])).sorted() : values
    }
}

public enum ESCLError: LocalizedError {
    case unreachable(String)
    case busy
    case rejected(Int)
    case missingJob
    case invalidResponse
    case noDocument
    case timedOut
    /// The scanner delivered a cut-off image (connection dropped mid-transfer). Reuses the invalid-response message.
    case incompleteDocument

    public var errorDescription: String? {
        switch self {
        case .unreachable(let detail): loc("""
            Could not connect to the scanner. Is the printer on and on the same network as the Mac? (\(detail))
            """)
        case .busy: loc("The scanner is busy. If another job is running on the printer, wait for it to finish.")
        case .rejected(let code): loc("The scanner rejected the request (HTTP \(code)).")
        case .missingJob: loc("The scanner did not start the scan job.")
        case .invalidResponse, .incompleteDocument: loc("The scanner sent an invalid response.")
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
    /// How long a 404 on NextDocument right after job creation counts as "not ready yet".
    static let notReadyGrace = 5.0
    /// Smallest scan region edge (5 mm in 1/300 inch); anything smaller scans the whole glass.
    static let minimumRegionUnits = 5.0 / Units.millimetresPerInch * Units.esclUnitsPerInch

    /// One session for every client: clients are created freely (the printer monitor makes one every few
    /// seconds) and each `URLSession` would otherwise hold on to its resources. Timeouts are per request.
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// `requestTimeout` is how long a request may sit without data; a whole-glass scan at high
    /// resolution can take minutes, while a status check should give up within seconds.
    public init(baseURL: URL, requestTimeout: TimeInterval = 300) {
        self.init(baseURL: baseURL, requestTimeout: requestTimeout, session: Self.sharedSession) { try await Task.sleep(for: $0) }
    }

    /// Test seam: custom session (URLProtocol stub) and sleeper (no real waiting).
    init(
        baseURL: URL, requestTimeout: TimeInterval = 300, session: URLSession,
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
        let (data, response) = try await send(URLRequest(url: baseURL.appending(path: "ScannerStatus")))
        guard response.statusCode == 200 else { throw ESCLError.rejected(response.statusCode) }
        return ScannerStatus(xml: String(bytes: data, encoding: .utf8) ?? "")
    }

    /// Tells the scanner to drop a job, e.g. after the user cancelled. Errors are ignored.
    public func cancelJob(_ jobURL: URL) async {
        var request = URLRequest(url: jobURL)
        request.httpMethod = "DELETE"
        do {
            _ = try await send(request)
        } catch {
            Log.scanner.debug("Cancelling the job failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    public func capabilities() async throws -> ScannerCapabilities {
        let (data, response) = try await send(URLRequest(url: baseURL.appending(path: "ScannerCapabilities")))
        guard response.statusCode == 200 else { throw ESCLError.rejected(response.statusCode) }
        return ScannerCapabilities(xml: String(bytes: data, encoding: .utf8) ?? "")
    }

    /// Scans the glass and returns JPEG data. `region` is in 1/300 inch from the top-left corner;
    /// nil (or a region under 5 mm) scans the whole A4 area. `onBusy` is called with the seconds
    /// waited so far each time the scanner reports busy (409/503) and the request is about to be retried.
    public func scanPlaten(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil,
        onBusy: (@Sendable (Int) -> Void)? = nil
    ) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: "ScanJobs"))
        request.httpMethod = "POST"
        request.setValue("text/xml", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.jobXML(dpi: dpi, color: color, capabilities: capabilities, region: region).utf8)

        let jobURL = try await createJob(request, onBusy: onBusy)
        do {
            let (data, response) = try await nextDocument(of: jobURL)
            try Self.validate(data, response: response)
            return data
        } catch {
            // Free the scanner on an unstructured task (it does not inherit this task's cancellation) and
            // wait for it, so a finished scan call means the job is gone, e.g. when the app quits.
            let client = ESCLClient(baseURL: baseURL, requestTimeout: 5, session: session, sleep: sleep)
            Log.scanner.debug("Scan failed, deleting job: \(error.localizedDescription, privacy: .public)")
            await Task { await client.cancelJob(jobURL) }.value
            throw error
        }
    }

    private func createJob(_ request: URLRequest, onBusy: (@Sendable (Int) -> Void)?) async throws -> URL {
        var waited = 0.0
        var attempt = 0
        while true {
            try Task.checkCancellation()
            let (_, response) = try await send(request)
            switch response.statusCode {
            case 201:
                guard let location = response.value(forHTTPHeaderField: "Location"),
                      let url = Self.resolveJobURL(location: location, baseURL: baseURL)
                else { throw ESCLError.missingJob }
                return url
            case 409, 503:
                let hinted = response.value(forHTTPHeaderField: "Retry-After").flatMap { Double($0.trimmingCharacters(in: .whitespaces)) }
                let delay = hinted.map { min(max($0, 1), 30) } ?? min(Double(attempt + 1), 5)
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
        for attempt in 0..<120 {
            try Task.checkCancellation()
            let (data, response) = try await send(URLRequest(url: documentURL))
            let delay: Double
            switch response.statusCode {
            case 200 where !data.isEmpty: return (data, response)
            case 200: delay = min(0.25 * Double(1 << min(attempt, 4)), 2)
            case 503: delay = 1
            case 404 where waited < Self.notReadyGrace: delay = 1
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

    static func jobXML(dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil) -> String {
        // A4 portrait by default, always clipped to the glass.
        let area = scanArea(region: region, capabilities: capabilities).integral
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
          <pwg:DocumentFormat>image/jpeg</pwg:DocumentFormat>
        </scan:ScanSettings>
        """
    }

    /// One request with a single retry for a dropped connection (GET/DELETE also for timeouts; POST only when
    /// the connection was lost, i.e. no response arrived).
    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.timeoutInterval = requestTimeout
        let isPost = request.httpMethod == "POST"
        var retried = false
        while true {
            do {
                let (data, response) = try await session.data(for: request)
                guard let http = response as? HTTPURLResponse else { throw ESCLError.invalidResponse }
                return (data, http)
            } catch let error as URLError where error.code == .cancelled {
                throw CancellationError()
            } catch let error as URLError {
                let transient = error.code == .networkConnectionLost || (!isPost && error.code == .timedOut)
                guard transient, !retried else { throw ESCLError.unreachable(error.localizedDescription) }
                retried = true
                Log.scanner.debug("Retrying after \(error.localizedDescription, privacy: .public)")
                try await sleep(.milliseconds(300))
            }
        }
    }
}
