import CoreGraphics
import Foundation

/// The measurements behind the scanner calibration wizard, all on whole-glass scans: the lid and the frame from an
/// empty glass, then an ID-1 card pressed into the top-left and the bottom-right corner. The card's far sides are found
/// the way cutting finds them (the glass silhouette, then `EdgeProfile` across each side); its ISO size gives the
/// scale and how much of it the scanner does not show at each edge.
public enum Calibration {
    /// How far in from each edge of the glass the frame lines are looked for.
    static let frameReachMillimetres = 10.0
    /// A frame line is at least this many gray levels darker than the lid.
    static let frameContrast = 40
    /// A lid darker than this is the room seen through an open lid.
    static let darkestLid: UInt8 = 100
    /// Added to the widest frame measured: the frame lines' soft rims are lighter than `frameContrast`.
    static let frameMarginMillimetres = 0.5
    /// How far either side of a card's detected box its real edge is looked for.
    static let edgeReachMillimetres = 3.0
    /// Rounded corners left out of each side's profiles.
    static let cornerSkipMillimetres = 4.0
    /// A side within this distance of the frame counts as cut off: what is found there may be the frame line.
    static let cutMarginMillimetres = 1.0
    /// Lowest edge step calibration sets: the lamp's soft ramp beside a card falls up to 8 gray levels per pixel.
    static let lowestEdgeStep = 8.0

    // MARK: - Empty glass

    /// What an empty glass with the lid closed shows.
    public struct Glass: Sendable, Equatable {
        /// Gray level of the blank lid.
        public let lidLevel: Int
        /// Width of the dark frame lines along each edge, in millimetres (0 where there are none).
        public let frameMillimetres: [AutoCrop.Edge: Double]
    }

    /// The lid and frame of an empty-glass scan; nil when the lid looks open (the "lid" is the dark room).
    public static func glass(_ image: ScanImage) -> Glass? {
        guard let map = Deskew.GrayMap(image) else { return nil }
        let (width, height) = (map.width, map.height)
        let millimetre = Units.pixelsPerMillimetre(dpi: image.dpi)
        let reach = min(Int(frameReachMillimetres * millimetre), min(width, height) / 4)
        guard reach > 0 else { return nil }
        let lid = Deskew.lidLevel(width: width, height: height, skip: reach) { map.gray[$1 * width + $0] }
        guard lid >= darkestLid else { return nil }
        let dark = Int(lid) - frameContrast
        // Median of one column (or row) over the middle half of the other axis: dust or a card near one end is ignored.
        func median(_ line: Int, column: Bool) -> Int {
            let span = column ? (height / 4)..<(3 * height / 4) : (width / 4)..<(3 * width / 4)
            let values = span.map { column ? map.gray[$0 * width + line] : map.gray[line * width + $0] }.sorted()
            return Int(values[values.count / 2])
        }
        // Lines from the border inward; frame lines can have gaps between them, so the last dark one counts.
        func frame(_ lines: [Int], column: Bool) -> Double {
            let last = lines.indices.last { median(lines[$0], column: column) < dark }
            return last.map { Double($0 + 1) / millimetre } ?? 0
        }
        return Glass(lidLevel: Int(lid), frameMillimetres: [
            .left: frame(Array(0..<reach), column: true),
            .right: frame(Array((width - reach)..<width).reversed(), column: true),
            .top: frame(Array(0..<reach), column: false),
            .bottom: frame(Array((height - reach)..<height).reversed(), column: false)
        ])
    }

    // MARK: - Card in a corner

    public enum Corner: Sendable { case topLeft, bottomRight }

    /// Where a card's sides lie on a whole-glass scan, in millimetres from the image's left and top edges. A side cut
    /// off by the edge or lying in the frame, or not found, is nil.
    public struct Card: Sendable, Equatable {
        public var left: Double?, right: Double?, top: Double?, bottom: Double?
        /// The scan's size in millimetres.
        public var glass: CGSize
        /// Median of the steepest fall in brightness (gray levels per pixel) across the sides found.
        public var edgeFall: Double?
    }

    /// The card lying lengthwise nearest `corner`; nil when there is none in that quarter of the glass.
    public static func card(in image: ScanImage, corner: Corner, profile: ScannerProfile) -> Card? {
        let millimetre = Units.pixelsPerMillimetre(dpi: image.dpi), size = image.pixelSize
        guard let shape = AutoCrop.glassSilhouette(of: image, profile: profile), let map = Deskew.GrayMap(image) else { return nil }
        let target = corner == .topLeft ? CGPoint.zero : CGPoint(x: size.width, y: size.height)
        let rects = MultiCard.cards(in: shape, preview: image, fit: profile.id1FitMillimetres)
        guard let rect = rects.min(by: { hypot($0.midX - target.x, $0.midY - target.y) < hypot($1.midX - target.x, $1.midY - target.y) }),
              rect.width > rect.height,
              (rect.midX < size.width / 2) == (corner == .topLeft), (rect.midY < size.height / 2) == (corner == .topLeft)
        else { return nil }
        // The box's sides in Core Image space (y up), each with its outward direction.
        let top = size.height - rect.minY, bottom = size.height - rect.maxY
        let sides = [
            Side(start: CGPoint(x: rect.minX, y: top), end: CGPoint(x: rect.maxX, y: top), outward: CGVector(dx: 0, dy: 1)),
            Side(start: CGPoint(x: rect.minX, y: bottom), end: CGPoint(x: rect.maxX, y: bottom), outward: CGVector(dx: 0, dy: -1)),
            Side(start: CGPoint(x: rect.minX, y: bottom), end: CGPoint(x: rect.minX, y: top), outward: CGVector(dx: -1, dy: 0)),
            Side(start: CGPoint(x: rect.maxX, y: bottom), end: CGPoint(x: rect.maxX, y: top), outward: CGVector(dx: 1, dy: 0))
        ]
        let reach = edgeReachMillimetres * millimetre
        var falls: [Double] = []
        // Distance in millimetres of each side's edge from the image's left or top edge.
        func fit(_ side: Side, step: Double) -> EdgeProfile.SideFit? {
            EdgeProfile.sideFit(in: map, side: (side.start, side.end), outward: side.outward, reach: reach,
                                cornerSkip: cornerSkipMillimetres * millimetre, step: step)
        }
        let found = sides.map { side -> Double? in
            // Edges softer than the profile's step are looked for again at the lowest step calibration may set.
            guard let fit = fit(side, step: profile.edgeStep) ?? fit(side, step: lowestEdgeStep) else { return nil }
            let edge = CGPoint(x: (side.start.x + side.end.x) / 2 + side.outward.dx * fit.offset,
                               y: (side.start.y + side.end.y) / 2 + side.outward.dy * fit.offset)
            falls.append(contentsOf: steepestFalls(in: map, side: side, at: fit.offset, millimetre: millimetre))
            return side.outward.dx == 0 ? (size.height - edge.y) / millimetre : edge.x / millimetre
        }
        let glass = CGSize(width: size.width / millimetre, height: size.height / millimetre)
        let cut = profile.frameMillimetres + cutMarginMillimetres
        func inside(_ value: Double?, _ extent: Double) -> Double? { value.flatMap { $0 > cut && $0 < extent - cut ? $0 : nil } }
        falls.sort()
        return Card(
            left: inside(found[2], glass.width), right: inside(found[3], glass.width),
            top: inside(found[0], glass.height), bottom: inside(found[1], glass.height),
            glass: glass, edgeFall: falls.isEmpty ? nil : falls[falls.count / 2]
        )
    }

    /// One side of a card's box in Core Image space, with its outward direction.
    private struct Side {
        let start: CGPoint, end: CGPoint, outward: CGVector
    }

    /// The steepest fall (gray levels over one pixel, as `EdgeProfile.edgeIndex` measures it) within a millimetre of
    /// a side's found edge, at a few places along it.
    private static func steepestFalls(
        in map: Deskew.GrayMap, side: Side, at offset: Double, millimetre: Double
    ) -> [Double] {
        let along = CGVector(dx: side.end.x - side.start.x, dy: side.end.y - side.start.y)
        return stride(from: 0.2, through: 0.8, by: 0.1).compactMap { share -> Double? in
            let base = CGPoint(x: side.start.x + along.dx * share + side.outward.dx * offset,
                               y: side.start.y + along.dy * share + side.outward.dy * offset)
            let values = stride(from: millimetre, through: -millimetre, by: -0.5).compactMap { step in
                map.level(CGPoint(x: base.x + side.outward.dx * step, y: base.y + side.outward.dy * step))
            }
            guard values.count > 2 else { return nil }
            return (1..<(values.count - 1)).map { values[$0 - 1] - values[$0 + 1] }.max()
        }
    }

    // MARK: - Result

    /// `base` with the empty glass's lid level and frame: what the card placements are measured with.
    public static func measuring(base: ScannerProfile, glass: Glass) -> ScannerProfile {
        var profile = base
        profile.lidLevel = glass.lidLevel
        let frame = (glass.frameMillimetres.values.max() ?? 0) + frameMarginMillimetres
        profile.frameMillimetres = (frame * 10).rounded(.up) / 10
        return profile
    }

    /// A calibrated profile and what was measured for it.
    public struct Result: Sendable, Equatable {
        public var profile: ScannerProfile
        public var frameMillimetres: [AutoCrop.Edge: Double]
        /// Millimetres of the card the scanner does not show at each edge; missing where no far side was found.
        public var lostMillimetres: [AutoCrop.Edge: Double]
        /// Measured size over ID-1 size; nil where no placement showed both sides of that axis.
        public var xScale: Double?, yScale: Double?
    }

    /// `base` with the measured values: lid level, frame, scale and edge step. A value not measured stays `base`'s.
    /// The edge step can only go down from `base`'s, for a scanner whose edges fall less steeply.
    public static func result(glass: Glass, topLeft: Card, bottomRight: Card, base: ScannerProfile) -> Result {
        let cards = [topLeft, bottomRight]
        func mean(_ values: [Double]) -> Double? { values.isEmpty ? nil : values.reduce(0, +) / Double(values.count) }
        let xScale = mean(cards.compactMap { card in
            card.left.flatMap { left in card.right.map { ($0 - left) / CardGeometry.id1LongSide } }
        })
        let yScale = mean(cards.compactMap { card in
            card.top.flatMap { top in card.bottom.map { ($0 - top) / CardGeometry.id1ShortSide } }
        })
        let width = CardGeometry.id1LongSide * (xScale ?? 1), height = CardGeometry.id1ShortSide * (yScale ?? 1)
        var lost: [AutoCrop.Edge: Double] = [:]
        lost[.left] = topLeft.right.map { max(0, width - $0) }
        lost[.top] = topLeft.bottom.map { max(0, height - $0) }
        lost[.right] = bottomRight.left.map { max(0, $0 + width - bottomRight.glass.width) }
        lost[.bottom] = bottomRight.top.map { max(0, $0 + height - bottomRight.glass.height) }

        var profile = measuring(base: base, glass: glass)
        profile.xScale = xScale ?? base.xScale
        profile.yScale = yScale ?? base.yScale
        if !lost.isEmpty {
            profile.lostEdgeMillimetres = Dictionary(uniqueKeysWithValues: lost.map { ($0.key.rawValue, ($0.value * 10).rounded() / 10) })
        }
        let falls = cards.compactMap(\.edgeFall).sorted()
        if !falls.isEmpty {
            profile.edgeStep = min(base.edgeStep, max(lowestEdgeStep, falls[falls.count / 2] / 2))
        }
        return Result(profile: profile, frameMillimetres: glass.frameMillimetres, lostMillimetres: lost, xScale: xScale, yScale: yScale)
    }
}
