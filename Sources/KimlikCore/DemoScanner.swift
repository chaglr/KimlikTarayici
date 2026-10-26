import CoreGraphics
import CoreText
import Foundation
import Synchronization

/// A scanner that is not there, for App Review and for trying the app without hardware. It answers the eSCL requests
/// `ESCLClient` sends (capabilities, status, scan jobs) from memory, through a URL protocol on the demo scanner's own
/// session, so the whole scan flow runs unchanged. The glass holds two made-up sample cards marked "SPECIMEN"; each
/// scan of the whole glass turns them over, so a preview, the fronts, a second preview and the backs read as a real
/// two-sided session.
public enum DemoScanner {
    /// A reserved name (`.invalid`), so no request can ever reach a real host.
    public static let host = "demo.beamscan.invalid"
    public static let scannerID = "demo"
    public static let baseURL = URL(string: "http://\(host)/eSCL")!
    /// Kept low so a full glass stays a small image.
    static let resolutions = [75, 100, 150, 200, 300, 600]

    /// Which side of the sample cards faces the glass now.
    static let showsBacks = Mutex(false)

    static let capabilitiesXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <scan:ScannerCapabilities xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
    xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
      <pwg:Version>2.63</pwg:Version>
      <pwg:MakeAndModel>Beam Scan Demo Scanner</pwg:MakeAndModel>
      <scan:Platen>
        <scan:PlatenInputCaps>
          <scan:MinWidth>8</scan:MinWidth>
          <scan:MaxWidth>2550</scan:MaxWidth>
          <scan:MinHeight>8</scan:MinHeight>
          <scan:MaxHeight>3508</scan:MaxHeight>
          <scan:SettingProfiles>
            <scan:SettingProfile>
              <scan:ColorModes>
                <scan:ColorMode>Grayscale8</scan:ColorMode>
                <scan:ColorMode>RGB24</scan:ColorMode>
              </scan:ColorModes>
              <scan:DocumentFormats>
                <pwg:DocumentFormat>image/jpeg</pwg:DocumentFormat>
              </scan:DocumentFormats>
              <scan:SupportedResolutions>
                <scan:DiscreteResolutions>
    \(resolutions.map { "            <scan:DiscreteResolution><scan:XResolution>\($0)</scan:XResolution>"
        + "<scan:YResolution>\($0)</scan:YResolution></scan:DiscreteResolution>" }.joined(separator: "\n"))
                </scan:DiscreteResolutions>
              </scan:SupportedResolutions>
            </scan:SettingProfile>
          </scan:SettingProfiles>
          <scan:SupportedIntents>
            <scan:Intent>Document</scan:Intent>
            <scan:Intent>Photo</scan:Intent>
            <scan:Intent>Preview</scan:Intent>
            <scan:Intent>TextAndGraphic</scan:Intent>
          </scan:SupportedIntents>
        </scan:PlatenInputCaps>
      </scan:Platen>
    </scan:ScannerCapabilities>
    """

    static let statusXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <scan:ScannerStatus xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
    xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
      <pwg:Version>2.63</pwg:Version>
      <pwg:State>Idle</pwg:State>
    </scan:ScannerStatus>
    """

    /// The scan a job settings document asks for: the whole glass at its resolution and colour, as a JPEG. A scan
    /// of the whole glass turns the cards over first. `ESCLClient` crops a region from the full glass itself, as it
    /// does for scanners that ignore the region.
    static func scan(settings xml: String) -> Data? {
        let root = ESCLXMLNode.parse(xml)
        let dpi = Int(root.firstDescendant("XResolution")?.value ?? "") ?? 300
        let isGray = root.firstDescendant("ColorMode")?.value == ScanColor.gray.rawValue
        let width = Int(root.firstDescendant("Width")?.value ?? "") ?? Glass.a4WidthUnits
        let backs = showsBacks.withLock { backs in
            if width >= Glass.a4WidthUnits - 8 { backs.toggle() }
            return backs
        }
        // The first whole-glass scan (the preview) turned `false` into `true`: the fronts show while it is true.
        return glass(dpi: min(dpi, 600), gray: isGray, backs: !backs)
    }

    /// The glass with both sample cards, one below the other, 3 cm in from the corner and 2 cm apart.
    static func glass(dpi: Int, gray: Bool, backs: Bool) -> Data? {
        let scale = Double(dpi) / Units.esclUnitsPerInch
        let width = Int(Double(Glass.a4WidthUnits) * scale), height = Int(Double(Glass.a4HeightUnits) * scale)
        let space = gray ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
        let info = gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: info) else { return nil }
        context.setFillColor(CGColor(gray: 0.97, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Top-left origin in 1/300 inch, as on the glass.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        let card = CGSize(width: 85.6 / Units.millimetresPerInch * Units.esclUnitsPerInch,
                          height: 53.98 / Units.millimetresPerInch * Units.esclUnitsPerInch)
        let margin = 30 / Units.millimetresPerInch * Units.esclUnitsPerInch
        let gap = 20 / Units.millimetresPerInch * Units.esclUnitsPerInch
        for (index, name) in ["ALEX SAMPLE", "SAM EXAMPLE"].enumerated() {
            let frame = CGRect(origin: CGPoint(x: margin, y: margin + Double(index) * (card.height + gap)), size: card)
            if backs { drawBack(in: context, frame: frame, number: index + 1) } else { drawFront(in: context, frame: frame, name: name) }
        }
        guard let image = context.makeImage() else { return nil }
        return ScanImage(cgImage: image, dpi: Double(dpi)).jpegData()
    }

    private static func drawFront(in context: CGContext, frame: CGRect, name: String) {
        card(in: context, frame: frame, fill: CGColor(red: 0.55, green: 0.75, blue: 0.70, alpha: 1))
        let unit = frame.width / 100
        context.setFillColor(CGColor(red: 0.10, green: 0.42, blue: 0.36, alpha: 1))
        context.fill(CGRect(x: frame.minX, y: frame.minY + 4 * unit, width: frame.width, height: 9 * unit))
        context.setFillColor(CGColor(gray: 0.62, alpha: 1))
        context.fill(CGRect(x: frame.minX + 5 * unit, y: frame.minY + 18 * unit, width: 26 * unit, height: 34 * unit))
        text("DEMO ID CARD", in: context, at: CGPoint(x: frame.minX + 5 * unit, y: frame.minY + 10.5 * unit), size: 5 * unit, white: true)
        text(name, in: context, at: CGPoint(x: frame.minX + 36 * unit, y: frame.minY + 24 * unit), size: 4.5 * unit)
        text("SPECIMEN", in: context, at: CGPoint(x: frame.minX + 36 * unit, y: frame.minY + 34 * unit), size: 7 * unit)
        text("VALID UNTIL 01.01.2035", in: context, at: CGPoint(x: frame.minX + 36 * unit, y: frame.minY + 44 * unit), size: 3.5 * unit)
    }

    private static func drawBack(in context: CGContext, frame: CGRect, number: Int) {
        card(in: context, frame: frame, fill: CGColor(red: 0.74, green: 0.79, blue: 0.86, alpha: 1))
        let unit = frame.width / 100
        let heading = CGPoint(x: frame.minX + 5 * unit, y: frame.minY + 12 * unit)
        text("SPECIMEN · NOT A REAL DOCUMENT", in: context, at: heading, size: 4 * unit)
        let lines = ["IDDEMO\(number)<<SAMPLE<<<<<<<<<<<<<<", "3501019M3501010DEMO<<<<<<<<<<4", "SAMPLE<<CARD<<<<<<<<<<<<<<<<<<"]
        for (index, line) in lines.enumerated() {
            text(line, in: context, at: CGPoint(x: frame.minX + 5 * unit, y: frame.minY + (40 + Double(index) * 6) * unit),
                 size: 4 * unit, monospaced: true)
        }
    }

    private static func card(in context: CGContext, frame: CGRect, fill: CGColor) {
        let path = CGPath(roundedRect: frame, cornerWidth: 37, cornerHeight: 37, transform: nil)
        context.addPath(path)
        context.setFillColor(fill)
        context.fillPath()
        context.addPath(path)
        context.setStrokeColor(CGColor(gray: 0.35, alpha: 1))
        context.setLineWidth(3)
        context.strokePath()
    }

    /// One line of text with its baseline at `point`, in the flipped (top-left) coordinates of the glass.
    private static func text(
        _ string: String, in context: CGContext, at point: CGPoint, size: Double, white: Bool = false, monospaced: Bool = false
    ) {
        let font = CTFontCreateWithName((monospaced ? "Menlo-Bold" : "Helvetica-Bold") as CFString, size, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: white ? 1 : 0.1, alpha: 1)
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: string, attributes: attributes))
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: point.x, y: point.y)
        context.scaleBy(x: 1, y: -1)
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }
}

/// Serves the demo scanner's requests. Registered only on the demo scanner's session (see `ScannerTLS`).
final class DemoScannerProtocol: URLProtocol, @unchecked Sendable {
    /// Finished scans waiting for their NextDocument request, by job id; each is handed out once.
    private static let jobs = Mutex<[String: Data]>([:])

    override static func canInit(with request: URLRequest) -> Bool { request.url?.host() == DemoScanner.host }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let path = url.path()
        switch (request.httpMethod ?? "GET", path) {
        case (_, let path) where path.hasSuffix("/ScannerCapabilities"):
            reply(200, body: Data(DemoScanner.capabilitiesXML.utf8), type: "text/xml")
        case (_, let path) where path.hasSuffix("/ScannerStatus"):
            reply(200, body: Data(DemoScanner.statusXML.utf8), type: "text/xml")
        case ("POST", let path) where path.hasSuffix("/ScanJobs"):
            let settings = String(bytes: Self.body(of: request), encoding: .utf8) ?? ""
            guard let scan = DemoScanner.scan(settings: settings) else { return reply(500) }
            let id = UUID().uuidString
            Self.jobs.withLock { $0[id] = scan }
            reply(201, headers: ["Location": DemoScanner.baseURL.appending(path: "ScanJobs/\(id)").absoluteString])
        case ("GET", let path) where path.hasSuffix("/NextDocument"):
            let id = url.deletingLastPathComponent().lastPathComponent
            if let scan = Self.jobs.withLock({ $0.removeValue(forKey: id) }) {
                reply(200, body: scan, type: "image/jpeg")
            } else {
                reply(404)
            }
        case ("DELETE", _):
            reply(200)
        default:
            reply(404)
        }
    }

    override func stopLoading() {}

    private func reply(_ status: Int, body: Data = Data(), type: String? = nil, headers: [String: String] = [:]) {
        var fields = headers
        fields["Content-Length"] = String(body.count)
        if let type { fields["Content-Type"] = type }
        guard let url = request.url,
              let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: fields)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !body.isEmpty { client?.urlProtocol(self, didLoad: body) }
        client?.urlProtocolDidFinishLoading(self)
    }

    /// A data task hands the body to the protocol as a stream, not in `httpBody`.
    private static func body(of request: URLRequest) -> Data {
        if let body = request.httpBody { return body }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
