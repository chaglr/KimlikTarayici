import CoreGraphics
import Foundation

public enum ScanColor: String, CaseIterable, Identifiable, Sendable {
    case color = "RGB24"
    case gray = "Grayscale8"

    public var id: Self { self }
    public var title: String { self == .color ? loc("Renkli") : loc("Gri") }
}

public struct ScannerCapabilities: Sendable, Equatable {
    public var version: String
    public var platenResolutions: [Int]
    /// Glass size in 1/300 inch.
    public var maxWidth: Int
    public var maxHeight: Int

    public static let fallback = ScannerCapabilities(
        version: "2.0", platenResolutions: [150, 200, 300, 600], maxWidth: Glass.a4WidthUnits, maxHeight: Glass.a4HeightUnits
    )

    public init(version: String, platenResolutions: [Int], maxWidth: Int, maxHeight: Int) {
        self.version = version
        self.platenResolutions = platenResolutions
        self.maxWidth = maxWidth
        self.maxHeight = maxHeight
    }

    public init(xml: String) {
        let platen = Self.section("scan:Platen", in: xml) ?? ""
        let resolutions = Set(Self.values("scan:XResolution", in: platen).compactMap(Int.init)).sorted()
        self.init(
            version: Self.values("pwg:Version", in: xml).first ?? Self.fallback.version,
            platenResolutions: resolutions.isEmpty ? Self.fallback.platenResolutions : resolutions,
            maxWidth: Self.values("scan:MaxWidth", in: platen).first.flatMap(Int.init) ?? Self.fallback.maxWidth,
            maxHeight: Self.values("scan:MaxHeight", in: platen).first.flatMap(Int.init) ?? Self.fallback.maxHeight
        )
    }

    private static func section(_ tag: String, in xml: String) -> String? {
        guard let start = xml.range(of: "<\(tag)>"), let end = xml.range(of: "</\(tag)>", range: start.upperBound..<xml.endIndex)
        else { return nil }
        return String(xml[start.upperBound..<end.lowerBound])
    }

    private static func values(_ tag: String, in xml: String) -> [String] {
        var result: [String] = []
        var cursor = xml.startIndex
        while let open = xml.range(of: "<\(tag)>", range: cursor..<xml.endIndex),
              let close = xml.range(of: "</\(tag)>", range: open.upperBound..<xml.endIndex) {
            result.append(xml[open.upperBound..<close.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines))
            cursor = close.upperBound
        }
        return result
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

    public var errorDescription: String? {
        switch self {
        case .unreachable(let detail): loc("Tarayıcıya bağlanılamadı. Yazıcı açık ve Mac ile aynı ağda mı? (\(detail))")
        case .busy: loc("Tarayıcı meşgul. Yazıcı ekranında başka bir işlem varsa bitmesini bekleyin.")
        case .rejected(let code): loc("Tarayıcı isteği reddetti (HTTP \(code)).")
        case .missingJob: loc("Tarayıcı tarama işini başlatmadı.")
        case .invalidResponse: loc("Tarayıcıdan geçersiz yanıt alındı.")
        case .noDocument: loc("Tarayıcı görüntü göndermedi. Kapağın kapalı ve camın boş olmadığını kontrol edin.")
        case .timedOut: loc("Tarama zaman aşımına uğradı.")
        }
    }
}

/// Minimal eSCL (AirScan) client: talks HTTP straight to the printer, no driver needed.
/// What the scanner reports about itself (`pwg:State` in ScannerStatus).
public enum ScannerState: String, Sendable {
    case idle = "Idle", processing = "Processing", testing = "Testing", stopped = "Stopped", down = "Down"

    public init(statusXML xml: String) {
        let value = xml.range(of: "<pwg:State>").flatMap { start in
            xml.range(of: "</pwg:State>", range: start.upperBound..<xml.endIndex).map {
                xml[start.upperBound..<$0.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        self = value.flatMap(ScannerState.init(rawValue:)) ?? .stopped
    }
}

public struct ESCLClient: Sendable {
    /// Root of the eSCL service, e.g. `http://192.168.1.20:8080/eSCL`.
    public let baseURL: URL
    private let requestTimeout: TimeInterval

    /// One session for every client: clients are created freely (the printer monitor makes one every few
    /// seconds) and each `URLSession` would otherwise hold on to its resources. Timeouts are per request.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        return URLSession(configuration: configuration)
    }()

    /// `requestTimeout` is how long a request may sit without data; a whole-glass scan at high
    /// resolution can take minutes, while a status check should give up within seconds.
    public init(baseURL: URL, requestTimeout: TimeInterval = 300) {
        self.baseURL = baseURL
        self.requestTimeout = requestTimeout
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
        let (data, response) = try await send(URLRequest(url: baseURL.appending(path: "ScannerStatus")))
        guard response.statusCode == 200 else { throw ESCLError.rejected(response.statusCode) }
        return ScannerState(statusXML: String(bytes: data, encoding: .utf8) ?? "")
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
    /// nil scans the whole A4 area.
    public func scanPlaten(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil
    ) async throws -> Data {
        var request = URLRequest(url: baseURL.appending(path: "ScanJobs"))
        request.httpMethod = "POST"
        request.setValue("text/xml", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(Self.jobXML(dpi: dpi, color: color, capabilities: capabilities, region: region).utf8)

        var location: String?
        for attempt in 0..<6 {
            let (_, response) = try await send(request)
            if response.statusCode == 201 {
                location = response.value(forHTTPHeaderField: "Location")
                break
            }
            guard response.statusCode == 503, attempt < 5 else {
                throw response.statusCode == 503 ? ESCLError.busy : ESCLError.rejected(response.statusCode)
            }
            try await Task.sleep(for: .seconds(2))
        }
        guard let location, let jobURL = URL(string: location, relativeTo: baseURL)?.absoluteURL else {
            throw ESCLError.missingJob
        }

        do {
            return try await nextDocument(of: jobURL)
        } catch is CancellationError {
            // Free the scanner on an unstructured task: it does not inherit this task's cancellation.
            let client = self
            Task { await client.cancelJob(jobURL) }
            throw CancellationError()
        }
    }

    private func nextDocument(of jobURL: URL) async throws -> Data {
        let documentURL = jobURL.appending(path: "NextDocument")
        for _ in 0..<120 {
            try Task.checkCancellation()
            let (data, response) = try await send(URLRequest(url: documentURL))
            switch response.statusCode {
            case 200 where !data.isEmpty: return data
            case 503: try await Task.sleep(for: .seconds(1))
            case 404, 410: throw ESCLError.noDocument
            default: throw ESCLError.rejected(response.statusCode)
            }
        }
        throw ESCLError.timedOut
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

    static func jobXML(dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil) -> String {
        // A4 portrait by default, always clipped to the glass.
        let glass = CGRect(
            x: 0, y: 0,
            width: min(Glass.a4WidthUnits, capabilities.maxWidth), height: min(Glass.a4HeightUnits, capabilities.maxHeight)
        )
        let area = (region ?? glass).intersection(glass).integral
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

    private func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.timeoutInterval = requestTimeout
        do {
            let (data, response) = try await Self.session.data(for: request)
            guard let http = response as? HTTPURLResponse else { throw ESCLError.invalidResponse }
            return (data, http)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch let error as URLError {
            throw ESCLError.unreachable(error.localizedDescription)
        }
    }
}
