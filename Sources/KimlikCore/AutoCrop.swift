import CoreGraphics
import Foundation
import Vision

/// What the whole-glass preview shows, computed from one silhouette pass.
public struct GlassAnalysis: Sendable, Equatable {
    /// The card to scan (top-left origin pixels), as `AutoCrop.detectCard` finds it; nil when none.
    public let cardRect: CGRect?
    /// Every card-sized object in `MultiCard.detectCards` order.
    public let cardRects: [CGRect]
    public let warnings: [AutoCrop.GlassWarning]
}

public enum AutoCrop {
    /// Share of the image a Vision rectangle may cover: larger is the glass border, smaller is noise.
    static let visionAreaShare = 0.005..<0.85
    /// The working image's size divided by this gives the thin margin skipped along each side (0.4 %).
    static let contentMarginDivisor = 250
    /// A row needs more than width / this ink pixels to count as part of the card.
    static let minimumRowInkDivisor = 100
    /// A column needs more than (card rows) / this ink pixels to count as part of the card.
    static let minimumColumnInkDivisor = 50
    /// Blank runs up to the image size / this are bridged, so gaps inside the card do not split it.
    static let maximumGapDivisor = 60
    /// The lid check averages an edge band of the silhouette's width / this, but at least `minimumLidBand` pixels.
    static let lidBandDivisor = 30
    static let minimumLidBand = 3

    /// Finds the card on a flatbed scan. Returns a pixel rectangle with a top-left origin, or nil.
    /// The card's whole silhouette is used, pale borders included; printed ink alone sits millimetres
    /// inside the edge and would let a tilted card's corner fall outside the region that gets scanned.
    public static func detectCard(in image: ScanImage) -> CGRect? {
        silhouetteBounds(in: image) ?? contentBounds(in: image) ?? rectangleViaVision(in: image)
    }

    /// Analyses a whole-glass preview once: the silhouette is computed a single time and the card
    /// rectangle, all card rectangles and the warnings are derived from it.
    public static func analyse(_ preview: ScanImage, profile: ScannerProfile = .hpOfficeJet5200) -> GlassAnalysis {
        let shape = glassSilhouette(of: preview, profile: profile)
        let card = silhouetteBounds(in: preview, shape: shape, fit: profile.id1FitMillimetres) ?? contentBounds(in: preview)
            ?? rectangleViaVision(in: preview)
        return GlassAnalysis(
            cardRect: card,
            cardRects: shape.map { MultiCard.cards(in: $0, preview: preview, fit: profile.id1FitMillimetres) } ?? [],
            warnings: shape.map { warnings(in: $0, profile: profile) } ?? []
        )
    }

    static func silhouetteBounds(in image: ScanImage) -> CGRect? {
        silhouetteBounds(in: image, shape: glassSilhouette(of: image), fit: CardGeometry.id1FitMillimetres)
    }

    /// The silhouette of a whole-glass scan without its outer frame (`ScannerProfile.frameMillimetres`): the HP OfficeJet
    /// 5200 shows the glass frame there as dark lines, and a card near an edge joined them into one blob as big as
    /// the glass (six cards came back as seven, one of them twice).
    static func glassSilhouette(of image: ScanImage, profile: ScannerProfile = .hpOfficeJet5200) -> Deskew.Silhouette? {
        Deskew.silhouette(of: image, borderMillimetres: profile.frameMillimetres)
    }

    private static func silhouetteBounds(in image: ScanImage, shape: Deskew.Silhouette?, fit: Double) -> CGRect? {
        guard let shape, let quad = Deskew.inkQuad(in: image, shape: shape, fit: fit) else { return nil }
        let box = quad.bounds, size = image.pixelSize
        let rect = CGRect(x: box.minX, y: size.height - box.maxY, width: box.width, height: box.height)
            .intersection(CGRect(origin: .zero, size: size))
        let fraction = rect.width * rect.height / (size.width * size.height)
        guard ScanTuning.silhouetteAreaShare.contains(fraction) else { return nil }
        return padded(rect, image: image)
    }

    static func rectangleViaVision(in image: ScanImage) -> CGRect? {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.5
        request.maximumAspectRatio = 0.75
        request.minimumSize = 0.08
        request.minimumConfidence = 0.6
        request.maximumObservations = 12
        request.quadratureTolerance = 15
        do {
            try VNImageRequestHandler(cgImage: image.cgImage, options: [:]).perform([request])
        } catch {
            Log.vision.error("Rectangle detection failed: \(error.localizedDescription, privacy: .public)")
        }
        // Reject the glass border; prefer the whole card over small inner frames such as the photo box.
        let best = (request.results ?? [])
            .filter { visionAreaShare.contains(area($0)) }
            .max { area($0) * Double($0.confidence) < area($1) * Double($1.confidence) }
        guard let box = best?.boundingBox else { return nil }
        let size = image.pixelSize
        let rect = CGRect(
            x: box.minX * size.width, y: (1 - box.maxY) * size.height,
            width: box.width * size.width, height: box.height * size.height
        )
        return padded(rect, image: image)
    }

    /// Flatbed scans have a uniform white lid, so the densest block of non-white pixels is the card.
    static func contentBounds(in image: ScanImage, addPadding: Bool = true) -> CGRect? {
        let source = image.cgImage
        let scale = min(1, ScanTuning.silhouetteWorkingSize / Double(max(source.width, source.height)))
        let width = max(1, Int(Double(source.width) * scale)), height = max(1, Int(Double(source.height) * scale))
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let buffer = context.data else { return nil }
        context.interpolationQuality = .medium
        // Transparent pixels read as paper white, as in MultiCard.darkestDownscale.
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = buffer.bindMemory(to: UInt8.self, capacity: width * height)

        // Thin margin only: cards are usually pushed into the glass corner.
        let marginX = width / contentMarginDivisor, marginY = height / contentMarginDivisor
        let lid = Deskew.lidLevel(width: width, height: height) { pixels[$1 * width + $0] }
        let isInk = { (x: Int, y: Int) in ScanTuning.isMark(pixels[y * width + x], lid: lid, threshold: ScanTuning.inkThreshold) }
        var rowCounts = [Int](repeating: 0, count: height)
        for y in marginY..<(height - marginY) {
            for x in marginX..<(width - marginX) where isInk(x, y) { rowCounts[y] += 1 }
        }
        // Bitmap memory is top-down, so row 0 is the top of the image.
        guard let rows = densestRun(rowCounts, minimum: width / minimumRowInkDivisor, maxGap: height / maximumGapDivisor)
        else { return nil }
        var columnCounts = [Int](repeating: 0, count: width)
        for y in rows {
            for x in marginX..<(width - marginX) where isInk(x, y) { columnCounts[x] += 1 }
        }
        guard let columns = densestRun(
            columnCounts, minimum: rows.count / minimumColumnInkDivisor, maxGap: width / maximumGapDivisor
        ) else { return nil }
        let (top, bottom, left, right) = (rows.lowerBound, rows.upperBound, columns.lowerBound, columns.upperBound)
        // Per-axis inverse of the rounded working size, so the box maps back to the whole source.
        let inverseX = Double(source.width) / Double(width), inverseY = Double(source.height) / Double(height)
        let rect = CGRect(
            x: Double(left) * inverseX, y: Double(top) * inverseY,
            width: Double(right - left + 1) * inverseX, height: Double(bottom - top + 1) * inverseY
        )
        let fraction = rect.width * rect.height / (image.pixelSize.width * image.pixelSize.height)
        // Region scans are cut close around the card, so it may fill almost the whole image.
        guard ScanTuning.contentAreaShare.contains(fraction) else { return nil }
        return addPadding ? padded(rect, image: image) : rect
    }

    /// Problems seen on the glass. Raw values are stable ids; show `message` to the user.
    public enum GlassWarning: String, CaseIterable, Sendable {
        case lidOpen, severalObjects

        /// The warning in the user's language.
        public var message: String {
            switch self {
            case .lidOpen: loc("""
                The lid seems to be open: the background is not white, so the card edge may be detected wrongly. \
                Close the lid and scan again.
                """)
            case .severalObjects: loc("There is more than one object on the glass: only the largest was used. Place one card at a time.")
            }
        }
    }

    /// Problems visible in the low-resolution preview of the whole glass.
    public static func glassWarnings(in preview: ScanImage, profile: ScannerProfile = .hpOfficeJet5200) -> [GlassWarning] {
        Deskew.silhouette(of: preview).map { warnings(in: $0, profile: profile) } ?? []
    }

    static func warnings(in shape: Deskew.Silhouette, profile: ScannerProfile = .hpOfficeJet5200) -> [GlassWarning] {
        var warnings: [GlassWarning] = []
        // A closed lid shows itself all round; an open one shows the dark room along the glass edges. The lid is the
        // profile's, or for a scanner without one the lightest edge of this preview, so a grey lid is not open.
        // shortcut: an uncalibrated scanner's lid open all round looks like a dark lid and is not reported; calibration
        // sets `lidLevel`.
        let lid = profile.lidLevel
            ?? Int(Deskew.lidLevel(width: shape.width, height: shape.height) { shape.gray[$1 * shape.width + $0] })
        let band = max(minimumLidBand, shape.width / lidBandDivisor)
        var sum = 0, count = 0
        for y in 0..<shape.height {
            for x in 0..<shape.width where x < band || x >= shape.width - band || y < band || y >= shape.height - band {
                sum += Int(shape.gray[y * shape.width + x])
                count += 1
            }
        }
        if count > 0, sum / count < lid - profile.lidOpenMargin { warnings.append(.lidOpen) }
        // A second blob at least a quarter the size of the biggest is another card, not dust.
        let sizes = shape.blobSizes.sorted(by: >)
        if !warnings.contains(.lidOpen), sizes.count > 1,
           Double(sizes[1]) >= ScanTuning.secondObjectShare * Double(sizes[0]) {
            warnings.append(.severalObjects)
        }
        return warnings
    }

    public enum Edge: String, CaseIterable, Sendable {
        case left, top, right, bottom

        /// Side name in the user's language, as listed in "(left, top)"; the raw value is a stable id.
        public var title: String {
            switch self {
            case .left: loc("left")
            case .top: loc("top")
            case .right: loc("right")
            case .bottom: loc("bottom")
            }
        }
    }

    /// Which sides of the scan (as it appears on screen) the card reaches.
    public static func touchedEdges(_ rect: CGRect, of image: ScanImage) -> [Edge] {
        let tolerance = image.dpi * ScanTuning.edgeToleranceMillimetres / Units.millimetresPerInch, size = image.pixelSize
        return Edge.allCases.filter { edge in
            switch edge {
            case .left: rect.minX <= tolerance
            case .top: rect.minY <= tolerance
            case .right: rect.maxX >= size.width - tolerance
            case .bottom: rect.maxY >= size.height - tolerance
            }
        }
    }

    /// The contiguous run of indices above `minimum` (bridging gaps up to `maxGap`) with the most ink.
    /// Ignores dust and stray marks elsewhere on the glass.
    static func densestRun(_ counts: [Int], minimum: Int, maxGap: Int) -> ClosedRange<Int>? {
        var best: (range: ClosedRange<Int>, ink: Int)?
        var start: Int?, last = 0, ink = 0
        func close() {
            if let start, ink > best?.ink ?? 0 { best = (start...last, ink) }
        }
        for (index, count) in counts.enumerated() where count > minimum {
            if start != nil, index - last > maxGap + 1 {
                close()
                start = nil
                ink = 0
            }
            if start == nil { start = index }
            last = index
            ink += count
        }
        close()
        return best?.range
    }

    private static func area(_ observation: VNRectangleObservation) -> Double {
        observation.boundingBox.width * observation.boundingBox.height
    }

    /// Adds about half a millimetre so the card edge is not shaved off.
    private static func padded(_ rect: CGRect, image: ScanImage) -> CGRect {
        let pad = image.dpi * ScanTuning.detectionPaddingMillimetres / Units.millimetresPerInch
        return rect.insetBy(dx: -pad, dy: -pad).intersection(CGRect(origin: .zero, size: image.pixelSize))
    }
}
