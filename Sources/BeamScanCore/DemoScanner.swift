import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Synchronization

/// A scanner that is not there, for App Review and for trying the app without hardware. It answers the eSCL requests
/// `ESCLClient` sends (capabilities, status, scan jobs) from memory, through a URL protocol on the demo scanner's own
/// session, so the whole scan flow runs unchanged. The glass holds six made-up sample cards marked "SPECIMEN"; each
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

    /// How the demo behaves. The app always uses `standard`; the others imitate what other brands' scanners do, so
    /// tests can run the whole flow against each without the hardware.
    enum Profile: CaseIterable, Sendable {
        /// Glass 2550 × 3508 (1/300 in), JPEG, scan regions, Preview intent, 201 for a new job: like the HP.
        case standard
        case pngOnly, pdfOnly
        /// US Letter glass, 2550 × 3300.
        case letterGlass
        /// `MaxScanRegions` 0, and a job that still sends a region is refused with 400.
        case noRegions
        /// Previews come back at 150 dpi whatever was asked for.
        case snapsPreviewTo150
        /// A mid-grey lid instead of a white one.
        case greyLid
        /// A new job is answered with 200 instead of 201.
        case jobCreated200
    }

    static let profile = Mutex(Profile.standard)
    /// A made-up, fixed UUID, so a calibration of the demo scanner can be saved like any other.
    static let uuid = "00000000-0000-4000-8000-0000000000de"

    static var glassSize: (width: Int, height: Int) {
        profile.withLock { $0 } == .letterGlass ? (2550, Glass.letterHeightUnits) : (2550, Glass.a4HeightUnits)
    }

    static var capabilitiesXML: String {
        let current = profile.withLock { $0 }
        let format = switch current {
        case .pngOnly: "image/png"
        case .pdfOnly: "application/pdf"
        default: "image/jpeg"
        }
        let regions = current == .noRegions ? "\n      <scan:MaxScanRegions>0</scan:MaxScanRegions>" : ""
        let resolutionList = resolutions.map {
            "            <scan:DiscreteResolution><scan:XResolution>\($0)</scan:XResolution>"
                + "<scan:YResolution>\($0)</scan:YResolution></scan:DiscreteResolution>"
        }.joined(separator: "\n")
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <scan:ScannerCapabilities xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
        xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
          <pwg:Version>2.63</pwg:Version>
          <pwg:MakeAndModel>Beam Scan Demo Scanner</pwg:MakeAndModel>
          <scan:UUID>\(uuid)</scan:UUID>
          <scan:Platen>
            <scan:PlatenInputCaps>
              <scan:MinWidth>8</scan:MinWidth>
              <scan:MaxWidth>\(glassSize.width)</scan:MaxWidth>
              <scan:MinHeight>8</scan:MinHeight>
              <scan:MaxHeight>\(glassSize.height)</scan:MaxHeight>\(regions)
              <scan:SettingProfiles>
                <scan:SettingProfile>
                  <scan:ColorModes>
                    <scan:ColorMode>Grayscale8</scan:ColorMode>
                    <scan:ColorMode>RGB24</scan:ColorMode>
                  </scan:ColorModes>
                  <scan:DocumentFormats>
                    <pwg:DocumentFormat>\(format)</pwg:DocumentFormat>
                  </scan:DocumentFormats>
                  <scan:SupportedResolutions>
                    <scan:DiscreteResolutions>
        \(resolutionList)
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
    }

    static let statusXML = """
    <?xml version="1.0" encoding="UTF-8"?>
    <scan:ScannerStatus xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
    xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
      <pwg:Version>2.63</pwg:Version>
      <pwg:State>Idle</pwg:State>
    </scan:ScannerStatus>
    """

    /// A job the demo turns down, as some scanners do: a region sent to the `noRegions` profile.
    static func refuses(settings xml: String) -> Bool {
        profile.withLock { $0 } == .noRegions && ESCLXMLNode.parse(xml).firstDescendant("ScanRegion") != nil
    }

    /// The scan a job settings document asks for: the whole glass at its resolution and colour, in the profile's
    /// format. A preview turns the cards over first. `ESCLClient` crops a region from the full glass itself, as it
    /// does for scanners that ignore the region.
    static func scan(settings xml: String) -> Data? {
        let root = ESCLXMLNode.parse(xml)
        let current = profile.withLock { $0 }
        let isPreview = root.firstDescendant("Intent")?.value == "Preview"
        var dpi = min(Int(root.firstDescendant("XResolution")?.value ?? "") ?? 300, 600)
        if isPreview, current == .snapsPreviewTo150 { dpi = 150 }
        let isGray = root.firstDescendant("ColorMode")?.value == ScanColor.gray.rawValue
        let backs = showsBacks.withLock { backs in
            if isPreview { backs.toggle() }
            return backs
        }
        // The first preview turned `false` into `true`: the fronts show while it is true.
        guard let image = glass(dpi: dpi, gray: isGray, backs: !backs, lid: current == .greyLid ? 0.6 : 0.97) else { return nil }
        let scan = ScanImage(cgImage: image, dpi: Double(dpi))
        switch current {
        case .pngOnly: return pngData(image)
        case .pdfOnly: return pdfData(scan)
        default: return scan.jpegData()
        }
    }

    /// The names on the sample cards, in reading order on the glass.
    static let names = ["ALEX SAMPLE", "SAM EXAMPLE", "ROBIN TEST", "KIM DEMO", "LEE SPECIMEN", "NOOR MODEL"]

    /// The glass with the sample cards in two columns, 12 mm in from the left, 30 mm from the top, 15 mm apart
    /// across and 20 mm down.
    static func glass(dpi: Int, gray: Bool, backs: Bool, lid: Double = 0.97) -> CGImage? {
        let scale = Double(dpi) / Units.esclUnitsPerInch
        let width = Int(Double(glassSize.width) * scale), height = Int(Double(glassSize.height) * scale)
        let space = gray ? CGColorSpaceCreateDeviceGray() : CGColorSpaceCreateDeviceRGB()
        let info = gray ? CGImageAlphaInfo.none.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: info) else { return nil }
        context.setFillColor(CGColor(gray: lid, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Top-left origin in 1/300 inch, as on the glass.
        context.translateBy(x: 0, y: CGFloat(height))
        context.scaleBy(x: scale, y: -scale)
        let card = CGSize(width: 85.6 / Units.millimetresPerInch * Units.esclUnitsPerInch,
                          height: 53.98 / Units.millimetresPerInch * Units.esclUnitsPerInch)
        let unitsPerMillimetre = Units.esclUnitsPerInch / Units.millimetresPerInch
        for (index, name) in names.enumerated() {
            let column = Double(index % 2), row = Double(index / 2)
            let origin = CGPoint(x: 12 * unitsPerMillimetre + column * (card.width + 15 * unitsPerMillimetre),
                                 y: 30 * unitsPerMillimetre + row * (card.height + 20 * unitsPerMillimetre))
            let frame = CGRect(origin: origin, size: card)
            if backs { drawBack(in: context, frame: frame, number: index + 1) } else { drawFront(in: context, frame: frame, name: name) }
        }
        return context.makeImage()
    }

    private static func pngData(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// One PDF page the size of the glass, holding the scan.
    private static func pdfData(_ scan: ScanImage) -> Data? {
        let points = Units.pointsPerInch / scan.dpi
        var box = CGRect(x: 0, y: 0, width: scan.pixelSize.width * points, height: scan.pixelSize.height * points)
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, nil) else { return nil }
        context.beginPDFPage(nil)
        context.draw(scan.cgImage, in: box)
        context.endPDFPage()
        context.closePDF()
        return data as Data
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
            if DemoScanner.refuses(settings: settings) { return reply(400) }
            guard let scan = DemoScanner.scan(settings: settings) else { return reply(500) }
            let id = UUID().uuidString
            Self.jobs.withLock { $0[id] = scan }
            let created = DemoScanner.profile.withLock { $0 } == .jobCreated200 ? 200 : 201
            reply(created, headers: ["Location": DemoScanner.baseURL.appending(path: "ScanJobs/\(id)").absoluteString])
        case ("GET", let path) where path.hasSuffix("/NextDocument"):
            let id = url.deletingLastPathComponent().lastPathComponent
            if let scan = Self.jobs.withLock({ $0.removeValue(forKey: id) }) {
                reply(200, body: scan, type: Self.contentType(of: scan))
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

    /// The media type of a finished scan, from its first bytes.
    private static func contentType(of data: Data) -> String {
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "image/png" }
        if data.starts(with: Array("%PDF".utf8)) { return "application/pdf" }
        return "image/jpeg"
    }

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
