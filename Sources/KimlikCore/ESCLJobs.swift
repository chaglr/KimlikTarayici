import CoreGraphics
import Foundation

extension ESCLClient {
    static let previewIntent = "Preview"

    /// `isPreview` asks for the scanner's quick preview mode (`scan:Intent` Preview), otherwise `intent` is
    /// sent; either only when the scanner offers it.
    static func jobXML(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil, isPreview: Bool = false,
        intent: ScanIntent = .automatic, inputSource: ScanInputSource = .platen,
        brightness: Int? = nil, contrast: Int? = nil
    ) -> String {
        // A4 portrait by default, always clipped to the glass.
        let area = inputSource == .platen ? scanArea(region: region, capabilities: capabilities).integral
            : CGRect(x: 0, y: 0, width: Glass.a4WidthUnits, height: Glass.a4HeightUnits)
        let dpi = inputSource == .feeder ? Documents.feederDPI(dpi, capabilities: capabilities) : dpi
        let requested = inputSource == .feeder ? Documents.intent(capabilities.feederIntents)
            : (isPreview ? previewIntent : intent.esclValue)
        let intents = inputSource == .feeder ? capabilities.feederIntents : capabilities.intents
        let adjustments = ScanAdjustmentSupport.xml("Brightness", value: brightness, support: capabilities.brightnessSupport)
            + ScanAdjustmentSupport.xml("Contrast", value: contrast, support: capabilities.contrastSupport)
        let intent = requested.flatMap { intents.contains($0) ? "\n  <scan:Intent>\($0)</scan:Intent>" : nil } ?? ""
        let format = inputSource == .platen ? capabilities.platenDocumentFormat : "image/jpeg"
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
          <pwg:InputSource>\(inputSource.rawValue)</pwg:InputSource>
          <scan:ColorMode>\(color.rawValue)</scan:ColorMode>
          <scan:XResolution>\(dpi)</scan:XResolution>
          <scan:YResolution>\(dpi)</scan:YResolution>
          <pwg:DocumentFormat>\(format)</pwg:DocumentFormat>\(intent)\(adjustments)
        </scan:ScanSettings>
        """
    }
}

extension ESCLClient {
    /// Parses a capabilities reply. No platen section means it is not an eSCL scanner (a web page, an empty body),
    /// so no capabilities are invented for it.
    static func capabilities(xml: String) throws -> ScannerCapabilities {
        guard ESCLXMLNode.parse(xml).firstDescendant("Platen") != nil else { throw ESCLError.invalidResponse }
        return ScannerCapabilities(xml: xml)
    }

    /// Errors that mean the secure connection itself failed (certificate or handshake), not a dropped connection.
    static let tlsFailureCodes: Set<URLError.Code> = [
        .secureConnectionFailed, .serverCertificateHasBadDate, .serverCertificateUntrusted,
        .serverCertificateNotYetValid, .clientCertificateRejected, .clientCertificateRequired
    ]

    /// Timeout for each request of a multi-page feeder job.
    public static let multiPageTimeout: TimeInterval = 300

    /// How long a platen request may sit without data before it counts as stalled.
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
    /// Most pages taken from one feeder job; the OfficeJet feeder holds 35 sheets.
    static let maxFeederPages = 200
    /// First wait in seconds after an empty NextDocument reply; it doubles up to `maxEmptyPollDoublings` times.
    static let emptyPollDelay = 0.25
    static let maxEmptyPollDoublings = 4
    /// Longest wait in seconds between NextDocument requests after empty replies.
    static let maxEmptyPollWait = 2.0
    /// Wait in seconds after a NextDocument reply saying the scanner is busy or the page is not ready yet.
    static let documentRetryDelay = 1.0
}
