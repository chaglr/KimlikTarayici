import CoreGraphics
import Foundation
import os

/// Unit conversion factors.
public enum Units {
    /// Millimetres in one inch.
    public static let millimetresPerInch = 25.4
    /// Resolution of eSCL scan regions: positions and sizes are in 1/300 inch.
    public static let esclUnitsPerInch = 300.0
    /// PDF points in one inch.
    public static let pointsPerInch = 72.0

    /// Pixels per millimetre at `dpi`.
    public static func pixelsPerMillimetre(dpi: Double) -> Double { dpi / millimetresPerInch }
}

extension Int {
    /// Converts without trapping: NaN becomes 0, infinities and out-of-range values saturate.
    init(saturating value: Double) {
        if value.isNaN {
            self = 0
        } else if value >= Double(Int.max) {
            self = .max
        } else if value <= Double(Int.min) {
            self = .min
        } else {
            self = Int(value)
        }
    }
}

/// Dimensions of the ID-1 card (ISO/IEC 7810) and tolerances for recognising one.
public enum CardGeometry {
    /// Long side in millimetres.
    public static let id1LongSide = 85.6
    /// Short side in millimetres.
    public static let id1ShortSide = 53.98
    /// Size in millimetres, long side first.
    public static let id1 = CGSize(width: id1LongSide, height: id1ShortSide)
    /// Corner radius in millimetres of an ID-1 card (ISO 7810).
    public static let id1CornerRadius = 3.18
    /// An outline within this many millimetres of ID-1 is a card of that standard shape and is cut at exactly
    /// that size; the HP OfficeJet 5200 measured real cards 0.4–2.4 mm too big.
    public static let id1FitMillimetres = 3.0
    /// Largest corner radius in millimetres ISO 7810 allows a card (3.18 ± 0.30).
    public static let largestCornerRadius = 3.48
    /// Long-to-short side ratio (85.6 / 53.98, rounded).
    public static let id1AspectRatio = 1.586
    /// How far an outline's ratio may differ from `id1AspectRatio` and still count as a card (fraction).
    public static let aspectTolerance = 0.05
    /// Smallest long-to-short ratio at which an outline is treated as card-shaped rather than squarish.
    public static let minimumCardRatio = 1.45
    /// A blob must cover this share of an ID-1 card's area to count as a card, not dust.
    public static let minimumAreaShare = 0.25
    /// Ink a blob needs (as a share of an ID-1 card's area) to be more than an empty outline or a speck of dust.
    public static let minimumInkShare = 0.002
    /// Resolution at which card detection runs; pages scanned at a higher dpi are scaled down to it first.
    public static let detectionDPI = 150.0
    /// Size difference in millimetres beyond which a card no longer matches the other side's size.
    public static let sizeMismatchMillimetres = 2.5
}

/// Thresholds and sizes for finding and cutting out cards in scans.
public enum ScanTuning {
    /// Highest resolution of the whole-glass fallback scan (no card found); keeps memory and time in check.
    public static let wholeGlassMaxDPI = 600
    /// Gray level below which a pixel is darker than the white lid (blank lid scans at about 252).
    public static let silhouetteThreshold: UInt8 = 244
    /// Gray level below which a pixel counts as ink when looking for the card's content.
    public static let inkThreshold: UInt8 = 215
    /// Darker silhouette levels tried for a card's outline, to leave out the pale shadow along its edges: gray levels
    /// below the lid (235, 225, 210 and 190 on a white lid at 252).
    public static let shadowFreeOffsets = [17, 27, 42, 62]
    /// How far either side of a fitted ID-1 outline its card's real edges are looked for.
    public static let registrationMillimetres = 2.0
    /// Profiles taken across each side.
    public static let registrationProfiles = 40
    /// Smallest fall in brightness (gray levels per pixel) taken for a card's edge; the lamp's soft ramp beside a card
    /// falls 2-8 per pixel, the edge of a pale yellow card against the lid about 15.
    public static let registrationStep = 12.0
    /// Pixels the profiles' edges may differ by and still lie on one line.
    public static let registrationAgreement = 1.0
    /// Share of a side's profiles that must agree before the side counts as found; a side partly printed white on
    /// a white card shows no edge in the rest.
    public static let registrationMinimumSupport = 0.35
    /// Share of the edges found along a side that must lie on one line.
    public static let registrationAgreeingShare = 0.7
    /// How far (share of the size) two found sides may lie from the ID-1 size apart and still both be used: the
    /// scanner draws cards about 0.25 % narrow.
    public static let registrationSizeTolerance = 0.006
    /// Largest turn the card's edges may give the outline, in degrees.
    public static let registrationDegrees = 1.0
    /// Widest line of shadow under a card, in pixels.
    public static let shadowLinePixels = 8.0
    /// Mean gray level of a strip (4 px) along the edge below which the card reaches the border.
    public static let borderThreshold: UInt8 = 240
    /// Mean gray level of the preview's edge band below which the lid is considered open.
    public static let lidOpenMeanGray = 200

    /// The gray level of a blank white lid, which the thresholds above are measured from.
    static let whiteLid = 252

    /// Whether a pixel stands out from the lid this scan shows, by the same margin a `threshold` above keeps from
    /// a white lid. A white lid (248 and up) keeps the tuned rule exactly: darker than `threshold`. Any other lid,
    /// grey or dark as some scanners have, counts a pixel that differs from it by that margin either way, so a pale
    /// card on a grey lid, lighter than the lid itself, is found too.
    static func isMark(_ gray: UInt8, lid: UInt8, threshold: UInt8) -> Bool {
        guard lid < 248 else { return gray < threshold }
        return abs(Int(gray) - Int(lid)) > whiteLid - Int(threshold)
    }
    /// Longest side in pixels of the downscaled image used to find the silhouette and content (about 8 px/mm).
    public static let silhouetteWorkingSize = 800.0
    /// Longest side in pixels of the downscaled image used for text orientation (about 24 px/mm).
    public static let textWorkingSize = 2200.0
    /// Pixels skipped around the silhouette mask's border.
    public static let silhouetteBorderSkip = 2
    /// Radius in millimetres by which the silhouette grows so a card's print and pale border join into one blob.
    public static let dilationMillimetres = 0.6
    /// How close in millimetres a card may come to the scan's edge before it counts as touching it. A glass
    /// silhouette skips the outer `glassFrameMillimetres`, so a card right at the edge starts about 1.7 mm in
    /// (after the detection padding); one placed 3 mm in, as asked, starts at 2.5 mm.
    public static let edgeToleranceMillimetres = 2.0
    /// Millimetres along each edge of a glass preview that show the scanner's frame, not the glass; cleared
    /// before cards are detected.
    public static let glassFrameMillimetres = 2.0
    /// Padding in millimetres added around a detected card so its edge is not shaved off.
    public static let detectionPaddingMillimetres = 0.5
    /// Smallest and largest share of the image a detected card may cover.
    public static let silhouetteAreaShare = 0.005...0.995
    /// Share range for the content bounds; region scans are cut close around the card.
    public static let contentAreaShare = 0.01...0.995
    /// A second blob at least this fraction of the biggest is another card, not dust.
    public static let secondObjectShare = 0.25
    /// Margin in millimetres kept around a cut-out card.
    public static let cardMarginMillimetres = 0.3
    /// Extra margin in millimetres for the retry when the card still touches the border.
    public static let retryMarginMillimetres = 3.0
    /// Tolerance in millimetres when matching Vision's rectangle to the ink outline.
    public static let outlineAgreementMillimetres = 3.0
    /// Millimetres of glass kept around each card when cutting it out of a multi-card scan.
    public static let multiCardCropPaddingMillimetres = 3.0
    /// Millimetres added around the union of all cards when scanning several at once.
    public static let multiCardRegionPaddingMillimetres = 4.0
    /// Millimetres added around the card region sent to the scanner.
    public static let scanRegionPaddingMillimetres = 3.0
    /// Minimum score (characters in clean words) before the text orientation is trusted.
    public static let minimumOrientationScore = 6
    /// The winning orientation must score this many times the runner-up.
    public static let orientationWinFactor = 1.5
}

/// Limits for importing dropped files.
public enum InputLimits {
    /// Maximum number of pages rasterized from one PDF to bound import memory use.
    public static let maxPDFPages = 50
    /// Files taken from one drop or open, and the largest file size in bytes.
    public static let maxFiles = 20
    public static let maxFileBytes = 100_000_000
}

/// Glass of an A4 flatbed scanner, in eSCL units (1/300 inch).
public enum Glass {
    public static let a4WidthUnits = 2480
    public static let a4HeightUnits = 3508
    /// US Letter is 11 inches long.
    public static let letterHeightUnits = 3300
}

/// The app's reverse-DNS name in one place: logger subsystem, queue labels and cache folders follow the bundle id, so
/// changing the id means only Info.plist and ../BeamScanIOS/Project.swift.
public enum AppIdentity {
    /// The running app's bundle id (`local.kimliktarayici.app` on the Mac, `.ios` on iPhone).
    public static let bundleID = Bundle.main.bundleIdentifier ?? "local.kimliktarayici.app"
    /// The bundle id without its last part, shared by both apps: `local.kimliktarayici`.
    public static let prefix = prefix(of: bundleID)

    static func prefix(of bundleID: String?) -> String {
        guard let bundleID, let dot = bundleID.lastIndex(of: "."), dot != bundleID.startIndex else { return "local.kimliktarayici" }
        return String(bundleID[..<dot])
    }
}

/// Loggers, one per area; visible in Console under the app's subsystem.
enum Log {
    static let subsystem = AppIdentity.bundleID
    static let vision = Logger(subsystem: subsystem, category: "vision")
    static let scanner = Logger(subsystem: subsystem, category: "scanner")
    static let imaging = Logger(subsystem: subsystem, category: "imaging")
}
