import CoreGraphics
import CoreImage
import Foundation
import Vision

/// A card cut out of a scan, straightened when it was placed at an angle.
public struct ExtractedCard: Sendable {
    public internal(set) var image: ScanImage
    /// Tilt that was removed, in degrees; 0 when the card was already straight or only cropped.
    public let correctedAngle: Double
    public let foundEdges: Bool
    /// Quarter turns (clockwise) applied so the card's text reads normally; 2 means it lay upside down.
    public var quarterTurns = 0
    /// Card size in millimetres without the margin, long side first; nil when no outline was found.
    public var cardSize: CGSize?
    /// An expected size was given (the other side of the same card) and no outline came close to it.
    public var sizeMismatch = false
    /// The card was cut off by the edge of the scan and the missing strip was filled with its edge colour.
    public var completedEdge = false
    /// The card's corners in the scan (pixels, top-left origin: top-left, top-right, bottom-right, bottom-left), where a
    /// crop by hand starts; nil when no outline was found.
    public var corners: [CGPoint]?
}

public enum Deskew {
    /// Cuts the card out of a flatbed scan along its real edges and removes tilt, keeping `margin`
    /// millimetres of background around it so the (rounded) card outline stays visible.
    /// The outline comes from the smallest rotated rectangle around the card's dark pixels (dust ignored);
    /// Vision's edge rectangle replaces it when it is a true, card-shaped rectangle that fits that outline.
    /// `expectedSize` (mm, long side first) is the other side of the same card: front and back are the
    /// same size, so the outline closest to it wins when several are plausible.
    /// `completesCutEdges`: an ID-1 card cut off by the image's edge is completed to its full size (see `ExtractedCard
    /// .completedEdge`). Only for images whose edges hold no glass frame, i.e. `MultiCard.crops`.
    public static func extractCard(
        from image: ScanImage, margin: Double = ScanTuning.cardMarginMillimetres, fixUpsideDown: Bool = true,
        expectedSize: CGSize? = nil, completesCutEdges: Bool = false, profile: ScannerProfile = .hpOfficeJet5200
    ) -> ExtractedCard {
        let card = cutOut(
            from: image, margin: margin, expectedSize: expectedSize, completesCutEdges: completesCutEdges, profile: profile
        )
        guard fixUpsideDown, card.foundEdges else { return card }
        var result = card
        (result.image, result.quarterTurns) = TextOrientation.upright(card.image)
        return result
    }

    private static func cutOut(
        from image: ScanImage, margin: Double, expectedSize: CGSize?, completesCutEdges: Bool, profile: ScannerProfile
    ) -> ExtractedCard {
        guard let content = AutoCrop.contentBounds(in: image, addPadding: false) ?? AutoCrop.rectangleViaVision(in: image) else {
            return ExtractedCard(image: image, correctedAngle: 0, foundEdges: false)
        }
        let millimetre = Units.pixelsPerMillimetre(dpi: image.dpi)
        let ink = tightestInkQuad(in: image, millimetre: millimetre, profile: profile), fit = profile.id1FitMillimetres
        // Compare Vision with the dust-free outline rather than the raw ink box.
        let expected = ink.map { quad in
            let box = quad.bounds
            return CGRect(x: box.minX, y: image.pixelSize.height - box.maxY, width: box.width, height: box.height)
        } ?? content
        let isPrintOnly = ink.map { isPrintOfWhiteCard($0, millimetre: millimetre, fit: fit) } ?? false
        let vision = cardQuad(in: image, near: expected, around: isPrintOnly ? ink : nil, fit: fit).flatMap { $0.isRectangular ? $0 : nil }
        let visionTrusted = vision.map { quad in
            guard let ink else { return true }
            return isPrintOnly || quad.agrees(with: ink, tolerance: ScanTuning.outlineAgreementMillimetres * millimetre)
                || (quad.isCardShaped && ink.contains(quad, slack: millimetre))
        } ?? false

        var chosen = visionTrusted ? vision : ink ?? vision
        var mismatch = false
        if let expectedSize {
            // Front and back are the same card: take whichever outline matches the other side's size.
            func error(_ quad: Quad) -> Double { quad.sizeError(to: expectedSize, millimetre: millimetre) }
            let candidates = [vision, ink].compactMap { $0 }
            chosen = candidates.min { error($0) < error($1) } ?? chosen
            mismatch = chosen.map { error($0) > CardGeometry.sizeMismatchMillimetres } ?? true
        }
        if let measuredQuad = chosen {
            // An ID-1 card always has the same shape; its shadow made the outline up to 2 mm too big.
            let cut = cutSides(of: measuredQuad, in: image, tolerance: millimetre)
            let completes = completesCutEdges && cut != .zero
            let fitted = cut == .zero || completes ? measuredQuad.fittedToID1(millimetre: millimetre, cutSides: cut, fit: fit) : nil
            let quad = fitted.map { completes ? $0 : registered($0, in: image, millimetre: millimetre, profile: profile) } ?? measuredQuad
            logOutline(measuredQuad.sizeInMillimetres(millimetre), angle: quad.angle, dpi: image.dpi)
            // A card that is not ID-1 sized, or is cut off and not completed, keeps the size it was measured at.
            // If the card still touches the border, the outline was off: retry once with a wider margin.
            let filled = completes && fitted != nil
            for extra in [0.0, ScanTuning.retryMarginMillimetres] {
                let expandedQuad = quad.expanded(by: (margin + extra) * millimetre)
                guard let straight = straighten(image, quad: expandedQuad, extendingEdges: filled) else { break }
                // With no margin asked for, the card is meant to fill the image. A completed card's filled side
                // always reaches the border.
                if extra > 0 || margin < 1 || filled || !touchesBorder(straight) {
                    // The lid left around the card for safety is not shown: it is made transparent, size unchanged.
                    let shown = clearingLid(
                        around: straight, margin: (margin + extra) * millimetre,
                        knownCorner: fitted == nil ? nil : CardGeometry.id1CornerRadius * millimetre
                    ) ?? straight
                    return ExtractedCard(
                        image: shown, correctedAngle: quad.angle, foundEdges: true, cardSize: quad.sizeInMillimetres(millimetre),
                        sizeMismatch: mismatch, completedEdge: filled, corners: quad.corners(imageHeight: image.pixelSize.height)
                    )
                }
            }
        }
        let marginPixels = margin * millimetre
        let padded = content.insetBy(dx: -marginPixels, dy: -marginPixels)
        return ExtractedCard(image: image.cropped(to: padded) ?? image, correctedAngle: 0, foundEdges: true)
    }

    /// Card corners in Core Image space (pixels, bottom-left origin).
    struct Quad {
        var topLeft, topRight, bottomLeft, bottomRight: CGPoint

        /// Moves every edge outwards by `distance` pixels along the card's own axes, so tilt is respected.
        func expanded(by distance: Double) -> Quad {
            expanded(horizontally: distance, vertically: distance)
        }

        /// Moves the left and right edges out by `horizontally` and the top and bottom by `vertically` pixels.
        func expanded(horizontally: Double, vertically: Double) -> Quad {
            func step(_ start: CGPoint, _ end: CGPoint) -> CGVector {
                let length = max(hypot(end.x - start.x, end.y - start.y), 1)
                return CGVector(dx: (end.x - start.x) / length, dy: (end.y - start.y) / length)
            }
            let across = step(topLeft, topRight), upward = step(bottomLeft, topLeft)
            func move(_ point: CGPoint, _ horizontal: Double, _ vertical: Double) -> CGPoint {
                CGPoint(
                    x: point.x + across.dx * horizontal + upward.dx * vertical,
                    y: point.y + across.dy * horizontal + upward.dy * vertical
                )
            }
            return Quad(
                topLeft: move(topLeft, -horizontally, vertically), topRight: move(topRight, horizontally, vertically),
                bottomLeft: move(bottomLeft, -horizontally, -vertically), bottomRight: move(bottomRight, horizontally, -vertically)
            )
        }

        /// Relabels the corners so the result needs the smallest turn; ID-1 shaped cards always come out
        /// landscape (Vision may call a short edge "top" when the card lies near 45°).
        func uprighted() -> Quad {
            let corners = [topLeft, topRight, bottomRight, bottomLeft]
            let options = (0..<4).map { turn in
                Quad(
                    topLeft: corners[turn], topRight: corners[(turn + 1) % 4],
                    bottomLeft: corners[(turn + 3) % 4], bottomRight: corners[(turn + 2) % 4]
                )
            }
            let lengths = [topLength, sideLength]
            let isCardShaped = (lengths.max() ?? 0) / max(lengths.min() ?? 1, 1) >= CardGeometry.minimumCardRatio
            let pool = isCardShaped ? options.filter { $0.topLength >= $0.sideLength } : options
            return pool.min { abs($0.angle) < abs($1.angle) } ?? self
        }

        /// The corners in image pixels with a top-left origin: top-left, top-right, bottom-right, bottom-left.
        func corners(imageHeight: Double) -> [CGPoint] {
            [topLeft, topRight, bottomRight, bottomLeft].map { CGPoint(x: $0.x, y: imageHeight - $0.y) }
        }

        var topLength: Double { hypot(topRight.x - topLeft.x, topRight.y - topLeft.y) }
        var sideLength: Double { hypot(topLeft.x - bottomLeft.x, topLeft.y - bottomLeft.y) }

        /// Tilt of the top edge in degrees.
        var angle: Double { atan2(topRight.y - topLeft.y, topRight.x - topLeft.x) * 180 / .pi }

        var bounds: CGRect {
            let corners = [topLeft, topRight, bottomLeft, bottomRight]
            let minX = corners.map(\.x).min() ?? 0, maxX = corners.map(\.x).max() ?? 0
            let minY = corners.map(\.y).min() ?? 0, maxY = corners.map(\.y).max() ?? 0
            return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        }
    }

    /// Accepts a Vision rectangle only if its outline matches the ink found on the glass, so inner frames
    /// (photo box, hologram) or the lid edge are never mistaken for the card.
    /// With `print` given, any ID-1 sized rectangle around that print is taken instead of one that matches `content`.
    static func cardQuad(
        in image: ScanImage, near content: CGRect, around print: Quad? = nil, fit: Double = CardGeometry.id1FitMillimetres
    ) -> Quad? {
        let request = VNDetectRectanglesRequest()
        request.minimumAspectRatio = 0.5
        request.maximumAspectRatio = 0.8
        request.minimumSize = 0.2
        request.minimumConfidence = 0.5
        request.maximumObservations = 8
        request.quadratureTolerance = 20
        do {
            try VNImageRequestHandler(cgImage: image.cgImage, options: [:]).perform([request])
        } catch {
            Log.vision.error("Card rectangle detection failed: \(error.localizedDescription, privacy: .public)")
        }

        let size = image.pixelSize
        // Content bounds include the ~1 mm edge shadow, so allow a few millimetres of slack.
        let tolerance = image.dpi * ScanTuning.outlineAgreementMillimetres / Units.millimetresPerInch
        let expected = CGRect(
            x: content.minX, y: size.height - content.maxY, width: content.width, height: content.height
        )
        func point(_ normalized: CGPoint) -> CGPoint { CGPoint(x: normalized.x * size.width, y: normalized.y * size.height) }
        func quads(_ observations: [VNRectangleObservation]) -> [Quad] {
            observations.map {
                Quad(
                    topLeft: point($0.topLeft), topRight: point($0.topRight),
                    bottomLeft: point($0.bottomLeft), bottomRight: point($0.bottomRight)
                )
            }
        }
        func matchesInk(_ quad: Quad) -> Bool {
            let box = quad.bounds
            return abs(box.minX - expected.minX) < tolerance && abs(box.maxX - expected.maxX) < tolerance
                && abs(box.minY - expected.minY) < tolerance && abs(box.maxY - expected.maxY) < tolerance
        }
        // Corners are where the straight edges meet, so rounded card corners do not pull them inwards.
        let millimetre = Units.pixelsPerMillimetre(dpi: image.dpi)
        func holdsPrint(_ quad: Quad) -> Bool {
            guard let print else { return false }
            return quad.contains(print, slack: millimetre)
                && quad.sizeError(to: CardGeometry.id1, millimetre: millimetre) <= fit
        }
        return quads(request.results ?? []).filter { print == nil ? matchesInk($0) : holdsPrint($0) }
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }?
            .uprighted()
    }

    /// Width in pixels of the strip checked along each edge.
    static let borderStrip = 4
    /// Pixels left out at both ends of each strip, so the corners do not count.
    static let borderCornerSkip = 40
    /// Images this small or smaller (pixels per side) are not checked at all.
    static let minimumBorderCheckSize = 100

    /// Raw measurement before any snapping: the data for calibrating scale and edge loss
    /// (`log stream --level debug --predicate 'subsystem == "local.kimliktarayici.app"'`).
    /// The lid-following ink outline, or when that is too far from an ID-1 card to be fitted, the one closest to ID-1
    /// among a few darker thresholds that fits one; with none that fits, the lid-following outline stays. The lid's
    /// shadow along a card lying askew is pale grey; at the lid-following level it added up to 7 mm to the outline,
    /// and a darker level leaves it out. Darker levels are only a fallback:
    /// they also eat into a card's pale rim, which moved well measured cards by a fraction of a millimetre.
    /// The darker levels lie `ScanTuning.shadowFreeOffsets` below the profile's lid, or below the lid this image shows
    /// when the profile has none.
    static func tightestInkQuad(in image: ScanImage, millimetre: Double, profile: ScannerProfile = .hpOfficeJet5200) -> Quad? {
        let fit = profile.id1FitMillimetres
        let lidFollowing = inkQuad(in: image, fit: fit)
        if let lidFollowing, lidFollowing.sizeError(to: CardGeometry.id1, millimetre: millimetre) <= fit {
            return lidFollowing
        }
        let lid = profile.lidLevel ?? ScanTuning.whiteLid
        let darker = ScanTuning.shadowFreeOffsets.compactMap { offset in
            let threshold = UInt8(clamping: lid - offset)
            return silhouette(of: image, threshold: threshold, followsLid: profile.lidLevel == nil)
                .flatMap { inkQuad(in: image, shape: $0, fit: fit) }
        }
        // A darker level only helps when it finds an ID-1 card. A larger document (a passport's tinted page) faded
        // into the lid there and left only its print, which was then cut out at ID-1 size.
        let card = darker.filter { $0.sizeError(to: CardGeometry.id1, millimetre: millimetre) <= fit }
            .min { $0.sizeError(to: CardGeometry.id1, millimetre: millimetre) < $1.sizeError(to: CardGeometry.id1, millimetre: millimetre) }
        return card ?? lidFollowing ?? darker.first
    }

    /// A white card's print stops millimetres short of its edges: an ink outline well short of ID-1 on either side.
    /// Its outline is then the faint edge Vision sees.
    static func isPrintOfWhiteCard(_ ink: Quad, millimetre: Double, fit: Double = CardGeometry.id1FitMillimetres) -> Bool {
        let size = ink.sizeInMillimetres(millimetre)
        return CardGeometry.id1LongSide - max(size.width, size.height) > fit
            || CardGeometry.id1ShortSide - min(size.width, size.height) > fit
    }

    private static func logOutline(_ measured: CGSize, angle: Double, dpi: Double) {
        let outline = String(format: "%.2f × %.2f mm, tilt %.2f°, %.0f dpi", measured.width, measured.height, angle, dpi)
        Log.imaging.debug("Card outline \(outline, privacy: .public)")
    }

    /// Sides of an outline cut off by the image's edge, in Core Image directions: -1 left or bottom, 1 right or top,
    /// 0 neither, 2 both.
    struct CutSides: Equatable {
        var horizontal = 0, vertical = 0
        static let zero = Self()
    }

    /// Which sides of `quad` lie within `tolerance` pixels of the image's edge.
    static func cutSides(of quad: Quad, in image: ScanImage, tolerance: Double) -> CutSides {
        let box = quad.bounds, size = image.pixelSize
        func side(_ low: Bool, _ high: Bool) -> Int { low && high ? 2 : low ? -1 : high ? 1 : 0 }
        return CutSides(
            horizontal: side(box.minX < tolerance, box.maxX > size.width - tolerance),
            vertical: side(box.minY < tolerance, box.maxY > size.height - tolerance)
        )
    }

    /// True when a `borderStrip` px strip along any edge is darker than blank glass, i.e. the card reaches the border.
    static func touchesBorder(_ image: ScanImage) -> Bool {
        let width = image.cgImage.width, height = image.cgImage.height
        guard width > minimumBorderCheckSize, height > minimumBorderCheckSize else { return false }
        let (strip, skip) = (borderStrip, borderCornerSkip)
        let strips = [
            CGRect(x: 0, y: skip, width: strip, height: height - 2 * skip),
            CGRect(x: width - strip, y: skip, width: strip, height: height - 2 * skip),
            CGRect(x: skip, y: 0, width: width - 2 * skip, height: strip),
            CGRect(x: skip, y: height - strip, width: width - 2 * skip, height: strip)
        ]
        let means = strips.map { strip -> UInt8 in
            guard let part = image.cropped(to: strip) else { return 255 }
            let context = CGContext(
                data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 1,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
            context?.interpolationQuality = .medium
            // Transparent pixels read as paper white, not as ink.
            context?.setFillColor(gray: 1, alpha: 1)
            context?.fill(CGRect(x: 0, y: 0, width: 1, height: 1))
            context?.draw(part.cgImage, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            return context?.data?.load(as: UInt8.self) ?? 255
        }
        // The lightest strip is bare lid (see `ScanTuning.isMark` for lids that are not white).
        let lid = means.max() ?? 255
        return means.contains { ScanTuning.isMark($0, lid: lid, threshold: ScanTuning.borderThreshold) }
    }

    /// One Core Image context for all straightening; creating one per call is expensive, and
    /// `CIContext` is documented as thread-safe.
    private static let ciContext = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.sRGB) as Any])

    /// `extendingEdges` repeats the scan's edge pixels beyond it (a card cut off there continues in its own colour);
    /// otherwise it is white beyond the scan's edge, in case the margin reaches past it.
    static func straighten(_ image: ScanImage, quad: Quad, extendingEdges: Bool = false) -> ScanImage? {
        let scan = CIImage(cgImage: image.cgImage)
        let input = extendingEdges ? scan.clampedToExtent() : scan.composited(over: CIImage(color: .white))
        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: quad.topLeft), forKey: "inputTopLeft")
        filter.setValue(CIVector(cgPoint: quad.topRight), forKey: "inputTopRight")
        filter.setValue(CIVector(cgPoint: quad.bottomLeft), forKey: "inputBottomLeft")
        filter.setValue(CIVector(cgPoint: quad.bottomRight), forKey: "inputBottomRight")
        guard let output = filter.outputImage else { return nil }
        // The warped extent has fractional, half-transparent border pixels that turn into a dark line
        // once the alpha is dropped: round the extent inwards and flatten onto white. It is trimmed by the same
        // amount on both sides, about its centre: the lid is later cleared by an equal margin on every side.
        let whole = output.extent
        let width = whole.width.rounded(.down) - 1, height = whole.height.rounded(.down) - 1
        // Moving the centred rectangle's fractional origin to zero keeps the trim exactly equal on both sides.
        let origin = CGAffineTransform(translationX: -(whole.midX - width / 2), y: -(whole.midY - height / 2))
        let extent = CGRect(x: 0, y: 0, width: width, height: height)
        let flattened = output.composited(over: CIImage(color: .white)).transformed(by: origin).cropped(to: extent)
        guard let straightened = ciContext.createCGImage(
            flattened, from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        ) else { return nil }
        return ScanImage(cgImage: straightened, dpi: image.dpi)
    }
}

extension Deskew {
    /// Cuts a document out of `image` along `corners` placed by hand (pixels, top-left origin: top-left, top-right,
    /// bottom-right, bottom-left), removing tilt and perspective. Nil for anything but four corners.
    public static func cutOut(_ image: ScanImage, corners: [CGPoint]) -> ScanImage? {
        guard corners.count == 4 else { return nil }
        let height = image.pixelSize.height
        func flipped(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x, y: height - point.y) }
        let quad = Quad(
            topLeft: flipped(corners[0]), topRight: flipped(corners[1]),
            bottomLeft: flipped(corners[3]), bottomRight: flipped(corners[2])
        )
        return straighten(image, quad: quad)
    }
}
