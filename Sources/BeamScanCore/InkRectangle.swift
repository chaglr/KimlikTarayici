import CoreGraphics
import Foundation

extension Deskew {
    /// Fewest outline points from which a rotated rectangle is fitted; fewer is a speck, not a card.
    private static let minimumOutlinePoints = 8
    /// The coarse angle sweep covers ±this many degrees; beyond 45° the rectangle repeats rotated by 90°.
    private static let sweepLimitDegrees = 45.0
    /// Step of the coarse sweep; the fine sweep then covers ±one coarse step around the best angle.
    private static let coarseStepDegrees = 0.5
    private static let fineStepDegrees = 0.02

    /// The smallest rotated rectangle around the card's dark pixels, in Core Image space.
    /// It needs no edge detection, so busy card backs (tables, holograms) cannot mislead it.
    static func inkQuad(in image: ScanImage, fit: Double = CardGeometry.id1FitMillimetres) -> Quad? {
        silhouette(of: image).flatMap { inkQuad(in: image, shape: $0, fit: fit) }
    }

    /// Same as `inkQuad(in:)` for an already computed silhouette of `image`.
    static func inkQuad(in image: ScanImage, shape: Silhouette, fit: Double = CardGeometry.id1FitMillimetres) -> Quad? {
        let points = inkOutline(of: shape, millimetre: Units.pixelsPerMillimetre(dpi: image.dpi) * shape.scale, fit: fit)
        guard points.count >= minimumOutlinePoints else { return nil }

        /// Extent of the points along the rotated axes `u` (along the card) and `v` (across it).
        struct Extent {
            var minU = Double.infinity, maxU = -Double.infinity, minV = Double.infinity, maxV = -Double.infinity
            var area: Double { (maxU - minU) * (maxV - minV) }
        }
        func box(at degrees: Double) -> Extent {
            let angle = degrees * .pi / 180, cosine = cos(angle), sine = sin(angle)
            var extent = Extent()
            for point in points {
                let along = point.x * cosine + point.y * sine, across = -point.x * sine + point.y * cosine
                (extent.minU, extent.maxU) = (min(extent.minU, along), max(extent.maxU, along))
                (extent.minV, extent.maxV) = (min(extent.minV, across), max(extent.maxV, across))
            }
            return extent
        }
        // Coarse sweep, then refine around the best angle.
        func tightest(_ angles: StrideThrough<Double>) -> Double? { angles.min { box(at: $0).area < box(at: $1).area } }
        var best = tightest(stride(from: -sweepLimitDegrees, through: sweepLimitDegrees, by: coarseStepDegrees)) ?? 0
        best = tightest(stride(from: best - coarseStepDegrees, through: best + coarseStepDegrees, by: fineStepDegrees)) ?? best

        let fit = box(at: best), angle = best * .pi / 180
        let axisU = CGVector(dx: cos(angle), dy: sin(angle)), axisV = CGVector(dx: -sin(angle), dy: cos(angle))
        // Points are top-left based (y down); Core Image wants y up.
        func corner(_ along: Double, _ across: Double) -> CGPoint {
            let x = axisU.dx * along + axisV.dx * across, y = axisU.dy * along + axisV.dy * across
            return CGPoint(x: x, y: image.pixelSize.height - y)
        }
        return Quad(
            topLeft: corner(fit.minU, fit.minV), topRight: corner(fit.maxU, fit.minV),
            bottomLeft: corner(fit.minU, fit.maxV), bottomRight: corner(fit.maxU, fit.maxV)
        ).uprighted()
    }

    /// Pixels clearly darker than the white lid (card body, print, dust), grouped into blobs.
    struct Silhouette {
        let width: Int, height: Int, scale: Double
        /// Source pixels per working pixel on each axis: the exact inverse of the rounded working size, so the
        /// working image maps back to the whole source (a single `scale` drifts by up to a few pixels).
        let inverseX: Double, inverseY: Double
        let gray: [UInt8]
        /// 1 where the pixel is darker than the lid.
        let mask: [UInt8]
        /// Blob label per pixel (0 = background) and the number of silhouette pixels in each blob.
        let labels: [Int32]
        let blobSizes: [Int]

        var largestLabel: Int32? {
            blobSizes.indices.max { blobSizes[$0] < blobSizes[$1] }.map { Int32($0 + 1) }
        }
    }

    /// Blank lid scans at ~252; anything below 244 counts, so a pale card is one solid blob and dust
    /// a few millimetres away stays a blob of its own. A 2 px frame at the image border is skipped, or
    /// `borderMillimetres` when that is wider. `threshold` nil follows the lid this image shows (see `ScanTuning.adapted`);
    /// so does an explicit one with `followsLid`, keeping its distance below a white lid from the lid this image shows.
    static func silhouette(
        of image: ScanImage, threshold: UInt8? = nil, followsLid: Bool = false,
        dilationMillimetres: Double = ScanTuning.dilationMillimetres, borderMillimetres: Double = 0
    ) -> Silhouette? {
        let source = image.cgImage
        // About 8 px per millimetre on a card-sized region scan: precise enough, and quick.
        let scale = min(1, ScanTuning.silhouetteWorkingSize / Double(max(source.width, source.height)))
        let width = max(1, Int(Double(source.width) * scale)), height = max(1, Int(Double(source.height) * scale))
        var gray = [UInt8](repeating: 255, count: width * height)
        let drawn = gray.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(
                data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drawn else { return nil }
        // Never more than half the image: an absurd dpi must not overflow the arithmetic further down.
        let skip = min(max(ScanTuning.silhouetteBorderSkip,
                           Int(saturating: (image.dpi * scale * borderMillimetres / Units.millimetresPerInch).rounded(.up))),
                       min(width, height) / 2)
        // An explicit threshold keeps the plain "darker than" rule unless asked to follow the lid; the default follows it.
        let lid: UInt8 = threshold == nil || followsLid ? lidLevel(width: width, height: height, skip: skip) { gray[$1 * width + $0] } : 255
        let threshold = threshold ?? ScanTuning.silhouetteThreshold
        var mask = [UInt8](repeating: 0, count: width * height)
        for y in skip..<max(skip, height - skip) {
            for x in skip..<max(skip, width - skip) where ScanTuning.isMark(gray[y * width + x], lid: lid, threshold: threshold) {
                mask[y * width + x] = 1
            }
        }
        // An absurd dpi must not overflow the window arithmetic: a window wider than the image is already everything.
        let wanted = image.dpi * scale * dilationMillimetres / Units.millimetresPerInch
        let radius = min(max(width, height), max(1, Int(saturating: wanted.rounded())))
        let grown = dilate(mask, width: width, height: height, radius: radius)
        let (labels, sizes) = label(grown, weights: mask, width: width)
        return Silhouette(
            width: width, height: height, scale: scale,
            inverseX: Double(source.width) / Double(width), inverseY: Double(source.height) / Double(height),
            gray: gray, mask: mask, labels: labels, blobSizes: sizes
        )
    }

    /// The lid's gray level: the median of a thin band along each edge, the lightest of the four. A card pushed
    /// against one or two edges darkens those bands, but at least one side of any scan shows bare lid.
    static func lidLevel(
        width: Int, height: Int, skip: Int = ScanTuning.silhouetteBorderSkip, pixel: (Int, Int) -> UInt8
    ) -> UInt8 {
        let band = max(3, min(width, height) / 60)
        guard width > 2 * (skip + band), height > 2 * (skip + band) else { return 255 }
        func median(_ columns: Range<Int>, _ rows: Range<Int>) -> UInt8 {
            var values: [UInt8] = []
            values.reserveCapacity(columns.count * rows.count)
            for y in rows { for x in columns { values.append(pixel(x, y)) } }
            values.sort()
            return values[values.count / 2]
        }
        let inner = (x: skip..<(width - skip), y: skip..<(height - skip))
        return [
            median(inner.x, skip..<(skip + band)), median(inner.x, (height - skip - band)..<(height - skip)),
            median(skip..<(skip + band), inner.y), median((width - skip - band)..<(width - skip), inner.y)
        ].max() ?? 255
    }

    /// Outermost pixel of the card's blobs in every row and column, in full-resolution pixels (y down).
    private static func inkOutline(of shape: Silhouette, millimetre: Double, fit: Double) -> [CGPoint] {
        let card = cardLabels(of: shape, millimetre: millimetre, fit: fit)
        guard !card.isEmpty else { return [] }
        let kept = zip(shape.mask, shape.labels).map { $0 == 1 && card.contains($1) ? UInt8(1) : 0 }
        return outline(of: kept, width: shape.width, height: shape.height).map {
            CGPoint(x: ($0.x + 0.5) * shape.inverseX, y: ($0.y + 0.5) * shape.inverseY)
        }
    }

    /// The largest blob, and when it is much smaller than a card (a white card on the white lid shows only its lines
    /// of print) the other blobs that still fit one ID-1 card with it. `millimetre` is in working pixels.
    static func cardLabels(of shape: Silhouette, millimetre: Double, fit: Double = CardGeometry.id1FitMillimetres) -> Set<Int32> {
        guard let largest = shape.largestLabel else { return [] }
        let cardArea = CardGeometry.id1LongSide * CardGeometry.id1ShortSide * millimetre * millimetre
        let dust = Int(cardArea * CardGeometry.minimumInkShare)
        var boxes: [Int32: CGRect] = [:]
        for y in 0..<shape.height {
            for x in 0..<shape.width where shape.mask[y * shape.width + x] == 1 {
                let label = shape.labels[y * shape.width + x]
                guard shape.blobSizes[Int(label) - 1] >= dust else { continue }
                let pixel = CGRect(x: x, y: y, width: 1, height: 1)
                boxes[label] = boxes[label]?.union(pixel) ?? pixel
            }
        }
        guard var union = boxes[largest], union.width * union.height < cardArea * whiteCardShare else { return [largest] }
        var labels: Set<Int32> = [largest]
        for (label, box) in boxes.sorted(by: { shape.blobSizes[Int($0.key) - 1] > shape.blobSizes[Int($1.key) - 1] })
        where label != largest && MultiCard.fitsID1(union.union(box), millimetre: millimetre, fit: fit) {
            union = union.union(box)
            labels.insert(label)
        }
        return labels
    }

    /// A largest blob covering less of a card than this is taken for the print of a white card, not the card.
    static let whiteCardShare = 0.8

    /// First and last set pixel of every row and every column of a 0/1 mask.
    private static func outline(of mask: [UInt8], width: Int, height: Int) -> [CGPoint] {
        var points: [CGPoint] = []
        var firstInColumn = [Int](repeating: -1, count: width), lastInColumn = [Int](repeating: -1, count: width)
        for y in 0..<height {
            var first = -1, last = -1
            for x in 0..<width where mask[y * width + x] == 1 {
                if first < 0 { first = x }
                last = x
                if firstInColumn[x] < 0 { firstInColumn[x] = y }
                lastInColumn[x] = y
            }
            if first >= 0 { points += [CGPoint(x: first, y: y), CGPoint(x: last, y: y)] }
        }
        for x in 0..<width where firstInColumn[x] >= 0 {
            points += [CGPoint(x: x, y: firstInColumn[x]), CGPoint(x: x, y: lastInColumn[x])]
        }
        return points
    }

    /// Square dilation with a sliding window, run separably over rows then columns.
    private static func dilate(_ mask: [UInt8], width: Int, height: Int, radius: Int) -> [UInt8] {
        var rows = [UInt8](repeating: 0, count: mask.count)
        for y in 0..<height {
            let base = y * width
            var window = 0
            for x in 0..<min(radius, width) { window += Int(mask[base + x]) }
            for x in 0..<width {
                if x + radius < width { window += Int(mask[base + x + radius]) }
                if x - radius - 1 >= 0 { window -= Int(mask[base + x - radius - 1]) }
                rows[base + x] = window > 0 ? 1 : 0
            }
        }
        var output = [UInt8](repeating: 0, count: mask.count)
        for x in 0..<width {
            var window = 0
            for y in 0..<min(radius, height) { window += Int(rows[y * width + x]) }
            for y in 0..<height {
                if y + radius < height { window += Int(rows[(y + radius) * width + x]) }
                if y - radius - 1 >= 0 { window -= Int(rows[(y - radius - 1) * width + x]) }
                output[y * width + x] = window > 0 ? 1 : 0
            }
        }
        return output
    }

    /// 4-connected labelling of `grown`; returns the label per pixel and the `weights` total per blob.
    private static func label(_ grown: [UInt8], weights: [UInt8], width: Int) -> (labels: [Int32], sizes: [Int]) {
        var labels = [Int32](repeating: 0, count: grown.count)
        var sizes: [Int] = []
        var stack: [Int] = []
        stack.reserveCapacity(4096)
        for start in 0..<grown.count where grown[start] == 1 && labels[start] == 0 {
            let current = Int32(sizes.count + 1)
            labels[start] = current
            stack.append(start)
            var weight = 0
            while let index = stack.popLast() {
                weight += Int(weights[index])
                let x = index % width
                // The four neighbours are checked inline to avoid an array allocation per pixel.
                if x > 0, grown[index - 1] == 1, labels[index - 1] == 0 {
                    labels[index - 1] = current
                    stack.append(index - 1)
                }
                if x < width - 1, grown[index + 1] == 1, labels[index + 1] == 0 {
                    labels[index + 1] = current
                    stack.append(index + 1)
                }
                if index >= width, grown[index - width] == 1, labels[index - width] == 0 {
                    labels[index - width] = current
                    stack.append(index - width)
                }
                if index + width < grown.count, grown[index + width] == 1, labels[index + width] == 0 {
                    labels[index + width] = current
                    stack.append(index + width)
                }
            }
            sizes.append(weight)
        }
        return (labels, sizes)
    }
}

extension Deskew.Quad {
    /// How much (fraction) opposite sides may differ in length for an outline to count as rectangular.
    private static let sideLengthTolerance = 0.03
    /// How far (degrees) a corner may be from a right angle for an outline to count as rectangular.
    private static let rightAngleToleranceDegrees = 2.0
    /// How far (degrees) two outlines' tilt may differ when they agree.
    private static let agreementAngleDegrees = 1.5

    /// Right angles and equal opposite sides; a skewed or trapezoid outline is not a card lying flat.
    var isRectangular: Bool {
        let bottom = hypot(bottomRight.x - bottomLeft.x, bottomRight.y - bottomLeft.y)
        let right = hypot(topRight.x - bottomRight.x, topRight.y - bottomRight.y)
        let sidesMatch = abs(topLength - bottom) / max(topLength, 1) < Self.sideLengthTolerance
            && abs(sideLength - right) / max(sideLength, 1) < Self.sideLengthTolerance
        let top = CGVector(dx: topRight.x - topLeft.x, dy: topRight.y - topLeft.y)
        let side = CGVector(dx: bottomLeft.x - topLeft.x, dy: bottomLeft.y - topLeft.y)
        let cosine = (top.dx * side.dx + top.dy * side.dy) / max(topLength * sideLength, 1)
        return sidesMatch && abs(cosine) < sin(Self.rightAngleToleranceDegrees * Double.pi / 180)
    }

    /// Long × short side in millimetres.
    func sizeInMillimetres(_ millimetre: Double) -> CGSize {
        CGSize(width: max(topLength, sideLength) / millimetre, height: min(topLength, sideLength) / millimetre)
    }

    private func unit(from start: CGPoint, to end: CGPoint) -> CGVector {
        let length = max(hypot(end.x - start.x, end.y - start.y), 1)
        return CGVector(dx: (end.x - start.x) / length, dy: (end.y - start.y) / length)
    }

    /// Largest difference, in millimetres, between this outline and `size` (long side first).
    func sizeError(to size: CGSize, millimetre: Double) -> Double {
        let own = sizeInMillimetres(millimetre)
        return max(abs(own.width - max(size.width, size.height)), abs(own.height - min(size.width, size.height)))
    }

    /// This outline resized to exactly an ID-1 card (tilt kept) when it measures within
    /// `CardGeometry.id1FitMillimetres` of one; nil for any other size, which keeps its measured outline.
    /// It grows about its centre, except across `cutSides` (see `Deskew.cutSides`): there the real, opposite edge
    /// stays where it was measured and the card grows over the cut. Cut on both sides of an axis gives nil.
    /// An outline taller than the card shrinks from the bottom: the scanner's light leaves a line of shadow under
    /// every card, and shrinking about the centre cut the top edge and corners and kept that line below.
    func fittedToID1(
        millimetre: Double, cutSides: Deskew.CutSides = .zero, fit: Double = CardGeometry.id1FitMillimetres
    ) -> Self? {
        guard sizeError(to: CardGeometry.id1, millimetre: millimetre) <= fit,
              cutSides.horizontal.magnitude < 2, cutSides.vertical.magnitude < 2 else { return nil }
        let long = CardGeometry.id1LongSide * millimetre, short = CardGeometry.id1ShortSide * millimetre
        let (top, side) = topLength >= sideLength ? (long, short) : (short, long)
        let grown = expanded(horizontally: (top - topLength) / 2, vertically: (side - sideLength) / 2)
        let before = bounds, after = grown.bounds
        // Core Image space: -1 keeps the top edge in place.
        let vertical = cutSides.vertical != 0 ? cutSides.vertical : (after.height < before.height ? -1 : 0)
        return grown.shifted(by: CGVector(
            dx: Double(cutSides.horizontal) * (after.width - before.width) / 2,
            dy: Double(vertical) * (after.height - before.height) / 2
        ))
    }

    func shifted(by offset: CGVector) -> Self {
        func move(_ point: CGPoint) -> CGPoint { CGPoint(x: point.x + offset.dx, y: point.y + offset.dy) }
        return Self(topLeft: move(topLeft), topRight: move(topRight), bottomLeft: move(bottomLeft), bottomRight: move(bottomRight))
    }

    /// Long-to-short side ratio of an ID-1 card (85.6 × 53.98 mm), within 5 %.
    var isCardShaped: Bool {
        let ratio = max(topLength, sideLength) / max(min(topLength, sideLength), 1)
        return abs(ratio - CardGeometry.id1AspectRatio) / CardGeometry.id1AspectRatio < CardGeometry.aspectTolerance
    }

    /// Every corner of `other` lies inside this quad, allowing `slack` pixels.
    func contains(_ other: Self, slack: Double) -> Bool {
        let ring = [topLeft, topRight, bottomRight, bottomLeft]
        let orientation = cross(ring[0], ring[1], ring[2]) >= 0 ? 1.0 : -1.0
        return [other.topLeft, other.topRight, other.bottomLeft, other.bottomRight].allSatisfy { point in
            (0..<4).allSatisfy { side in
                let start = ring[side], end = ring[(side + 1) % 4]
                let length = max(hypot(end.x - start.x, end.y - start.y), 1)
                return orientation * cross(start, end, point) / length >= -slack
            }
        }
    }

    private func cross(_ start: CGPoint, _ end: CGPoint, _ point: CGPoint) -> Double {
        (end.x - start.x) * (point.y - start.y) - (end.y - start.y) * (point.x - start.x)
    }

    var center: CGPoint {
        CGPoint(
            x: (topLeft.x + topRight.x + bottomLeft.x + bottomRight.x) / 4,
            y: (topLeft.y + topRight.y + bottomLeft.y + bottomRight.y) / 4
        )
    }

    /// Same position, size and tilt as `other`, within `tolerance` pixels and `agreementAngleDegrees`.
    func agrees(with other: Self, tolerance: Double) -> Bool {
        hypot(center.x - other.center.x, center.y - other.center.y) < tolerance
            && abs(topLength - other.topLength) < tolerance && abs(sideLength - other.sideLength) < tolerance
            && abs(angle - other.angle) < Self.agreementAngleDegrees
    }
}
