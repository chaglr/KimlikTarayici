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
}

public enum Deskew {
    /// Cuts the card out of a flatbed scan along its real edges and removes tilt, keeping `margin`
    /// millimetres of background around it so the (rounded) card outline stays visible.
    /// The outline comes from the smallest rotated rectangle around the card's dark pixels (dust ignored);
    /// Vision's edge rectangle replaces it when it is a true, card-shaped rectangle that fits that outline.
    /// `expectedSize` (mm, long side first) is the other side of the same card: front and back are the
    /// same size, so the outline closest to it wins when several are plausible.
    public static func extractCard(
        from image: ScanImage, margin: Double = ScanTuning.cardMarginMillimetres, fixUpsideDown: Bool = true, expectedSize: CGSize? = nil
    ) -> ExtractedCard {
        let card = cutOut(from: image, margin: margin, expectedSize: expectedSize)
        guard fixUpsideDown, card.foundEdges else { return card }
        var result = card
        (result.image, result.quarterTurns) = TextOrientation.upright(card.image)
        return result
    }

    private static func cutOut(from image: ScanImage, margin: Double, expectedSize: CGSize?) -> ExtractedCard {
        guard let content = AutoCrop.contentBounds(in: image, addPadding: false) ?? AutoCrop.rectangleViaVision(in: image) else {
            return ExtractedCard(image: image, correctedAngle: 0, foundEdges: false)
        }
        let millimetre = Units.pixelsPerMillimetre(dpi: image.dpi)
        let ink = inkQuad(in: image)
        // Compare Vision with the dust-free outline rather than the raw ink box.
        let expected = ink.map { quad in
            let box = quad.bounds
            return CGRect(x: box.minX, y: image.pixelSize.height - box.maxY, width: box.width, height: box.height)
        } ?? content
        let vision = cardQuad(in: image, near: expected).flatMap { $0.isRectangular ? $0 : nil }
        let visionTrusted = vision.map { quad in
            guard let ink else { return true }
            return quad.agrees(with: ink, tolerance: ScanTuning.outlineAgreementMillimetres * millimetre)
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
        if let quad = chosen {
            // Raw measurement before any snapping: the data for calibrating scale and edge loss
            // (`log stream --level debug --predicate 'subsystem == "local.kimliktarayici.app"'`).
            let measured = quad.sizeInMillimetres(millimetre)
            let outline = String(
                format: "%.2f × %.2f mm, tilt %.2f°, %.0f dpi", measured.width, measured.height, quad.angle, image.dpi
            )
            Log.imaging.debug("Card outline \(outline, privacy: .public)")
            // The card is cut at its real ID-1 size, centred on the measured outline, so the margin is not added.
            let snapped = quad.snapped(toMillimetres: CardGeometry.id1, millimetre: millimetre)
            // Only a card-shaped outline is forced to ID-1 size; other documents keep their own size.
            if quad.isCardShaped, let straight = straighten(image, quad: snapped).flatMap({ roundedCorners($0) }) {
                var card = ExtractedCard(image: straight, correctedAngle: quad.angle, foundEdges: true)
                card.cardSize = CardGeometry.id1
                card.sizeMismatch = mismatch
                return card
            }
            // If the card still touches the border, the outline was off: retry once with a wider margin.
            for extra in [0.0, ScanTuning.retryMarginMillimetres] {
                guard let straight = straighten(image, quad: quad.expanded(by: (margin + extra) * millimetre)) else { break }
                // With no margin asked for, the card is meant to fill the image.
                if extra > 0 || margin < 1 || !touchesBorder(straight) {
                    var card = ExtractedCard(image: straight, correctedAngle: quad.angle, foundEdges: true)
                    card.cardSize = quad.sizeInMillimetres(millimetre)
                    card.sizeMismatch = mismatch
                    return card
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
            func step(_ start: CGPoint, _ end: CGPoint) -> CGVector {
                let length = max(hypot(end.x - start.x, end.y - start.y), 1)
                return CGVector(dx: (end.x - start.x) / length * distance, dy: (end.y - start.y) / length * distance)
            }
            let across = step(topLeft, topRight), upward = step(bottomLeft, topLeft)
            func move(_ point: CGPoint, _ horizontal: Double, _ vertical: Double) -> CGPoint {
                CGPoint(
                    x: point.x + across.dx * horizontal + upward.dx * vertical,
                    y: point.y + across.dy * horizontal + upward.dy * vertical
                )
            }
            return Quad(
                topLeft: move(topLeft, -1, 1), topRight: move(topRight, 1, 1),
                bottomLeft: move(bottomLeft, -1, -1), bottomRight: move(bottomRight, 1, -1)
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
    static func cardQuad(in image: ScanImage, near content: CGRect) -> Quad? {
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
        return quads(request.results ?? []).filter(matchesInk)
            .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }?
            .uprighted()
    }

    /// Width in pixels of the strip checked along each edge.
    static let borderStrip = 4
    /// Pixels left out at both ends of each strip, so the corners do not count.
    static let borderCornerSkip = 40
    /// Images this small or smaller (pixels per side) are not checked at all.
    static let minimumBorderCheckSize = 100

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

    /// ID-1 cards have corners rounded with a 3.18 mm radius (ISO/IEC 7810). Outside those corners the pixels
    /// are transparent, so the cut shows the card's real outline and no background box.
    static func roundedCorners(_ image: ScanImage) -> ScanImage? {
        let width = image.cgImage.width, height = image.cgImage.height
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        let rect = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(image.cgImage, in: rect)
        let radius = CardGeometry.id1CornerRadius * image.dpi / Units.millimetresPerInch
        let outside = CGMutablePath()
        outside.addRect(rect)
        outside.addRoundedRect(in: rect, cornerWidth: radius, cornerHeight: radius)
        context.setBlendMode(.clear)
        context.addPath(outside)
        context.fillPath(using: .evenOdd)
        guard let cgImage = context.makeImage() else { return nil }
        return ScanImage(cgImage: cgImage, dpi: image.dpi)
    }

    static func straighten(_ image: ScanImage, quad: Quad) -> ScanImage? {
        // White beyond the scan's edge, in case the margin reaches past it.
        let input = CIImage(cgImage: image.cgImage).composited(over: CIImage(color: .white))
        guard let filter = CIFilter(name: "CIPerspectiveCorrection") else { return nil }
        filter.setValue(input, forKey: kCIInputImageKey)
        filter.setValue(CIVector(cgPoint: quad.topLeft), forKey: "inputTopLeft")
        filter.setValue(CIVector(cgPoint: quad.topRight), forKey: "inputTopRight")
        filter.setValue(CIVector(cgPoint: quad.bottomLeft), forKey: "inputBottomLeft")
        filter.setValue(CIVector(cgPoint: quad.bottomRight), forKey: "inputBottomRight")
        guard let output = filter.outputImage else { return nil }
        // The warped extent has fractional, half-transparent border pixels that turn into a dark line
        // once the alpha is dropped: round the extent inwards and flatten onto white.
        let extent = CGRect(
            x: output.extent.minX.rounded(.up), y: output.extent.minY.rounded(.up),
            width: output.extent.width.rounded(.down) - 1, height: output.extent.height.rounded(.down) - 1
        )
        let flattened = output.composited(over: CIImage(color: .white)).cropped(to: extent)
        guard let straightened = ciContext.createCGImage(
            flattened, from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
        ) else { return nil }
        return ScanImage(cgImage: straightened, dpi: image.dpi)
    }
}
