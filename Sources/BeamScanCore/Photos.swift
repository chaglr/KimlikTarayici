import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Physical size range of a photo on the glass, in millimetres. Anything smaller is dust or a scrap, anything
/// larger is not a single photo.
public struct PhotoSizeLimits: Sendable, Equatable {
    /// Shortest side a photo may have (a small passport-style print is about 30 mm).
    public var minimumSide: Double
    /// Longest and shortest side of the largest photo (A4, with a few millimetres of slack).
    public var maximumLongSide: Double
    public var maximumShortSide: Double

    public init(minimumSide: Double, maximumLongSide: Double, maximumShortSide: Double) {
        self.minimumSide = minimumSide
        self.maximumLongSide = maximumLongSide
        self.maximumShortSide = maximumShortSide
    }

    /// About 3 × 3 cm up to A4.
    public static let standard = Self(minimumSide: 25, maximumLongSide: 305, maximumShortSide: 218)

    /// Detection test for a blob's bounding box. A photo tilted up to about 5 degrees has a box up to 12 % larger
    /// than the photo, so the largest sizes get that allowance; the smallest size is exact. `extractPhoto` checks the
    /// photo's own outline afterwards.
    public func admitsBoundingBox(_ size: CGSize) -> Bool {
        let long = max(size.width, size.height), short = min(size.width, size.height)
        let tilt = 1.12
        return short >= minimumSide && long <= maximumLongSide * tilt && short <= maximumShortSide * tilt
    }

    /// Whether a rectangle of `size` millimetres (either orientation) fits.
    public func admits(_ size: CGSize) -> Bool {
        let long = max(size.width, size.height), short = min(size.width, size.height)
        return short >= minimumSide && long <= maximumLongSide && short <= maximumShortSide
    }
}

/// One high-resolution scan of the Photos mode: a region of the glass (nil for the whole glass) at `dpi`.
public struct PhotoScanJob: Sendable, Equatable {
    /// eSCL region in 1/300 inch; nil scans the whole glass.
    public let region: CGRect?
    public let dpi: Int
    /// The photo in the preview (pixels, top-left origin); nil for the whole-glass fallback.
    public let previewRect: CGRect?
}

/// Old photographs at the highest resolution: find every photo in a preview, plan one region scan per photo
/// (the scanner offers a single region per job), cut each one out straight.
public enum PhotoScan {
    /// Scans at or above this resolution may sit for minutes before the first byte arrives.
    public static let longScanMinimumDPI = 600
    /// Request timeout in seconds for such scans (instead of `ESCLClient.stallTimeout`).
    public static let longScanRequestTimeout: TimeInterval = 300
    /// Millimetres of glass scanned around each photo, so a tilted corner is never clipped.
    public static let regionPaddingMillimetres = 3.0
    /// Millimetres trimmed inside the detected outline, so no pale line of glass is left along the edges.
    public static let edgeTrimMillimetres = 0.3
    /// A blob must cover this share of the smallest photo's area to count; less is dust.
    public static let minimumAreaShare = 0.25
    /// JPEG quality of saved photos.
    public static let jpegQuality = 0.95

    /// The request timeout for a scan at `dpi`.
    public static func requestTimeout(forDPI dpi: Int) -> TimeInterval {
        dpi >= longScanMinimumDPI ? longScanRequestTimeout : ESCLClient.stallTimeout
    }

    /// Every photo-sized object in a whole-glass preview, in reading order, plus the glass warnings that matter
    /// here (an open lid; several objects are the point of this mode).
    public static func analyse(
        _ preview: ScanImage, limits: PhotoSizeLimits = .standard, profile: ScannerProfile = .hpOfficeJet5200
    ) -> (photos: [CGRect], warnings: [AutoCrop.GlassWarning]) {
        guard let shape = Deskew.silhouette(of: preview) else { return ([], []) }
        let warnings = AutoCrop.warnings(in: shape, profile: profile).filter { $0 != .severalObjects }
        return (photos(in: shape, preview: preview, limits: limits), warnings)
    }

    /// `analyse` without the warnings.
    public static func detectPhotos(in preview: ScanImage, limits: PhotoSizeLimits = .standard) -> [CGRect] {
        analyse(preview, limits: limits).photos
    }

    static func photos(in shape: Deskew.Silhouette, preview: ScanImage, limits: PhotoSizeLimits) -> [CGRect] {
        let pixelsPerMillimetre = Units.pixelsPerMillimetre(dpi: preview.dpi)
        let workingPixels = pixelsPerMillimetre * shape.scale
        let minimum = Int(saturating: limits.minimumSide * limits.minimumSide * workingPixels * workingPixels * minimumAreaShare)
        let rects = MultiCard.blobBounds(in: shape, preview: preview, minimumWeight: minimum).filter { rect in
            limits.admitsBoundingBox(CGSize(width: rect.width / pixelsPerMillimetre, height: rect.height / pixelsPerMillimetre))
        }
        return MultiCard.readingOrder(rects)
    }

    /// One job per photo at the highest platen resolution whose image stays within the decoder's pixel limit;
    /// with no photo, the whole glass at up to `ScanTuning.wholeGlassMaxDPI`.
    public static func jobs(for rects: [CGRect], previewDPI: Double, capabilities: ScannerCapabilities) -> [PhotoScanJob] {
        let resolutions = capabilities.platenResolutions.isEmpty
            ? ScannerCapabilities.fallback.platenResolutions : capabilities.platenResolutions.sorted()
        guard !rects.isEmpty else {
            let dpi = resolutions.last { $0 <= ScanTuning.wholeGlassMaxDPI } ?? resolutions.first ?? ScanTuning.wholeGlassMaxDPI
            return [PhotoScanJob(region: nil, dpi: dpi, previewRect: nil)]
        }
        return rects.compactMap { rect in
            guard let region = MultiCard.scanRegion(for: [rect], previewDPI: previewDPI, paddingMillimetres: regionPaddingMillimetres)
            else { return nil }
            let area = ESCLClient.scanArea(region: region, capabilities: capabilities)
            let dpi = resolutions.last { pixelCount(of: area, dpi: $0) <= Double(ImageLoader.maxPixelCount) } ?? resolutions.first ?? 300
            return PhotoScanJob(region: region, dpi: dpi, previewRect: rect)
        }
    }

    /// Pixels of an eSCL area (1/300 inch) scanned at `dpi`.
    static func pixelCount(of area: CGRect, dpi: Int) -> Double {
        let factor = Double(dpi) / Units.esclUnitsPerInch
        return area.width * factor * area.height * factor
    }

    /// Cuts the photo out of a region scan and removes its tilt, at full resolution. Returns the scan unchanged
    /// (with `foundEdges` false) when no photo-sized outline is found.
    public static func extractPhoto(from scan: ScanImage, limits: PhotoSizeLimits = .standard) -> ExtractedCard {
        let millimetre = Units.pixelsPerMillimetre(dpi: scan.dpi)
        // Photos keep the orientation they lay in: unlike ID cards they are not forced to landscape.
        guard let quad = Deskew.inkQuad(in: scan)?.leastTurned(), limits.admits(quad.sizeInMillimetres(millimetre)) else {
            return ExtractedCard(image: scan, correctedAngle: 0, foundEdges: false)
        }
        let trimmed = quad.expanded(by: -edgeTrimMillimetres * millimetre)
        guard let straight = Deskew.straighten(scan, quad: trimmed) else {
            return ExtractedCard(image: scan, correctedAngle: 0, foundEdges: false)
        }
        var photo = ExtractedCard(image: straight, correctedAngle: quad.angle, foundEdges: true)
        photo.cardSize = quad.sizeInMillimetres(millimetre)
        photo.corners = trimmed.corners(imageHeight: scan.pixelSize.height)
        return photo
    }
}

extension Deskew.Quad {
    /// The corner labelling that needs the smallest turn, whatever the aspect ratio.
    func leastTurned() -> Self {
        let corners = [topLeft, topRight, bottomRight, bottomLeft]
        return (0..<4).map { turn in
            Self(
                topLeft: corners[turn], topRight: corners[(turn + 1) % 4],
                bottomLeft: corners[(turn + 3) % 4], bottomRight: corners[(turn + 2) % 4]
            )
        }
        .min { abs($0.angle) < abs($1.angle) } ?? self
    }
}

/// File format of saved photos.
public enum PhotoFormat: String, CaseIterable, Identifiable, Sendable {
    case jpeg, tiff

    public var id: Self { self }
    /// Format name as shown in the picker; the same in every language.
    public var title: String { self == .jpeg ? "JPEG" : "TIFF" }
    public var fileExtension: String { self == .jpeg ? "jpg" : "tif" }
    var typeIdentifier: CFString { (self == .jpeg ? UTType.jpeg : UTType.tiff).identifier as CFString }
}

extension ScanImage {
    /// The image as a photo file: JPEG at `PhotoScan.jpegQuality` or LZW-compressed TIFF, with the scan
    /// resolution stored as its dpi. Never downscaled.
    public func photoData(_ format: PhotoFormat) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, format.typeIdentifier, 1, nil) else { return nil }
        var options: [CFString: Any] = [kCGImagePropertyDPIWidth: dpi, kCGImagePropertyDPIHeight: dpi]
        switch format {
        case .jpeg: options[kCGImageDestinationLossyCompressionQuality] = PhotoScan.jpegQuality
        case .tiff: options[kCGImagePropertyTIFFDictionary] = [kCGImagePropertyTIFFCompression: PhotoNaming.tiffLZW]
        }
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }
}

/// File names of saved photos: `Photo_<yyyy-MM-dd>_<n>.<ext>`, numbered on from files already in the folder.
public enum PhotoNaming {
    /// TIFF compression tag value for LZW.
    static let tiffLZW = 5

    /// The scan date as `yyyy-MM-dd` (Gregorian, independent of the user's locale).
    public static func dateStamp(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    public static func fileName(date: Date, number: Int, format: PhotoFormat, timeZone: TimeZone = .current) -> String {
        "Photo_\(dateStamp(date, timeZone: timeZone))_\(number).\(format.fileExtension)"
    }

    /// `count` names starting at number 1, skipping every name for which `exists` is true.
    public static func uniqueNames(
        count: Int, date: Date, format: PhotoFormat, timeZone: TimeZone = .current, exists: (String) -> Bool
    ) -> [String] {
        var names: [String] = []
        var number = 1
        while names.count < count {
            let name = fileName(date: date, number: number, format: format, timeZone: timeZone)
            if !exists(name) { names.append(name) }
            number += 1
        }
        return names
    }
}
