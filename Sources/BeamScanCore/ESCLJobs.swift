import CoreGraphics
import Foundation
import Synchronization

extension ESCLClient {
    static let previewIntent = "Preview"

    /// `isPreview` asks for the scanner's quick preview mode (`scan:Intent` Preview), otherwise `intent` is
    /// sent; either only when the scanner offers it. A preview covers the scanner's whole glass, whatever its size.
    /// `includeRegion` false leaves the region out for scanners that refuse one; they scan their whole glass.
    static func jobXML(
        dpi: Int, color: ScanColor, capabilities: ScannerCapabilities, region: CGRect? = nil, isPreview: Bool = false,
        intent: ScanIntent = .automatic, inputSource: ScanInputSource = .platen,
        brightness: Int? = nil, contrast: Int? = nil, includeRegion: Bool = true
    ) -> String {
        // A4 portrait by default, always clipped to the glass.
        let area = inputSource == .platen ? scanArea(region: region, capabilities: capabilities, wholeGlass: isPreview).integral
            : CGRect(x: 0, y: 0, width: min(Glass.a4WidthUnits, capabilities.feederMaxWidth),
                     height: min(Glass.a4HeightUnits, capabilities.feederMaxHeight))
        let dpi = inputSource == .feeder ? Documents.feederDPI(dpi, capabilities: capabilities) : dpi
        let requested = inputSource == .feeder ? Documents.intent(capabilities.feederIntents)
            : (isPreview ? previewIntent : intent.esclValue)
        let intents = inputSource == .feeder ? capabilities.feederIntents : capabilities.intents
        let adjustments = ScanAdjustmentSupport.xml("Brightness", value: brightness, support: capabilities.brightnessSupport)
            + ScanAdjustmentSupport.xml("Contrast", value: contrast, support: capabilities.contrastSupport)
        let intent = requested.flatMap { intents.contains($0) ? "\n  <scan:Intent>\($0)</scan:Intent>" : nil } ?? ""
        let format = inputSource == .platen ? capabilities.platenDocumentFormat : capabilities.feederDocumentFormat
        let (x, y, width, height) = (Int(area.minX), Int(area.minY), Int(area.width), Int(area.height))
        let regions = !includeRegion ? "" : """

          <pwg:ScanRegions>
            <pwg:ScanRegion>
              <pwg:ContentRegionUnits>escl:ThreeHundredthsOfInches</pwg:ContentRegionUnits>
              <pwg:XOffset>\(x)</pwg:XOffset>
              <pwg:YOffset>\(y)</pwg:YOffset>
              <pwg:Width>\(width)</pwg:Width>
              <pwg:Height>\(height)</pwg:Height>
            </pwg:ScanRegion>
          </pwg:ScanRegions>
        """
        return """
        <?xml version="1.0" encoding="UTF-8"?>
        <scan:ScanSettings xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
        xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
          <pwg:Version>\(capabilities.version)</pwg:Version>\(regions)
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
    /// Makes a platen scan match what was asked for, whatever the scanner did with the request:
    /// - a scanner that ignored the region and sent the whole glass gets the region cut out;
    /// - a scanner that used another resolution (some snap a preview to their own) gets the image resampled to the
    ///   requested one, so card positions and sizes computed from the request stay true.
    /// A PDF that needs neither comes back as it was; one that does becomes a JPEG.
    static func fitted(_ data: Data, area: CGRect, dpi: Int, hasRegion: Bool) throws -> Data {
        // A PDF is rasterized at the requested resolution, so its page size alone decides; it can still hold the
        // whole glass when the region was ignored.
        let image = try ImageLoader.load(data, dpi: Double(dpi))
        if hasRegion, let crop = image.croppingIgnoredRegion(area) {
            guard let encoded = crop.jpegData() else { throw ESCLError.invalidResponse }
            return encoded
        }
        let factor = Double(dpi) / Units.esclUnitsPerInch
        let scaleX = image.pixelSize.width / (area.width * factor), scaleY = image.pixelSize.height / (area.height * factor)
        // The same factor on both axes is another resolution; different factors are a smaller area, left alone.
        guard abs(scaleX - 1) > snappedResolutionTolerance, abs(scaleX / scaleY - 1) < snappedResolutionTolerance / 2,
              (0.25...4).contains(scaleX),
              let resampled = image.scaled(by: 1 / scaleX), let encoded = resampled.jpegData() else { return data }
        Log.scanner.debug("Scan came back at \(Int(Double(dpi) * scaleX)) dpi instead of \(dpi); resampled")
        return encoded
    }

    /// The area to scan, in 1/300 inch: the requested region clipped to the glass, or the whole glass
    /// when there is no region or it overlaps the glass by less than 5 mm in either direction.
    /// `wholeGlass` (previews) takes the scanner's whole glass, whatever its size (Letter, Legal, A3); otherwise the
    /// fallback is the A4 area. A region may lie anywhere on the glass.
    static func scanArea(region: CGRect?, capabilities: ScannerCapabilities, wholeGlass: Bool = false) -> CGRect {
        let glass = CGRect(x: 0, y: 0, width: capabilities.maxWidth, height: capabilities.maxHeight)
        let page = CGRect(
            x: 0, y: 0,
            width: min(Glass.a4WidthUnits, capabilities.maxWidth), height: min(Glass.a4HeightUnits, capabilities.maxHeight)
        )
        let fallback = wholeGlass ? glass : page
        guard let region else { return fallback }
        let area = region.intersection(glass)
        guard !area.isNull, area.width >= minimumRegionUnits, area.height >= minimumRegionUnits else { return fallback }
        return area
    }

    /// Scanners that refused a scan region this session, by scanner id; they get whole-glass scans, cropped here.
    static let regionlessScanners = Mutex<Set<String>>([])

    /// How far the delivered pixel size may be from the requested one before it counts as another resolution.
    static let snappedResolutionTolerance = 0.03

    /// Parses a capabilities reply. No platen section means it is not an eSCL scanner (a web page, an empty body),
    /// so no capabilities are invented for it.
    static func capabilities(xml: String) throws -> ScannerCapabilities {
        let root = ESCLXMLNode.parse(xml)
        // A sheet-fed scanner has a feeder and no glass; anything with neither is not a scanner.
        guard root.firstDescendant("Platen") != nil || root.firstDescendant("Adf") != nil else { throw ESCLError.invalidResponse }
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
