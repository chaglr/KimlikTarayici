import CoreGraphics
import Foundation

extension Deskew {
    /// An ID-1 outline moved onto the card's real edges. The outline it was fitted to can be off: the lamp leaves a
    /// soft ramp of grey on one side of every card, a bright rim on the other and a line of shadow underneath, and the
    /// scanner draws cards a fraction of a percent narrower than 85.6 mm. Profiles at right angles to each side find
    /// where the lid really ends: the first fall in brightness from the outside that is steep (a ramp is not), and
    /// past a line of shadow (a fall, a rise and another fall) the second one. A side counts when most profiles agree
    /// on one line. With both sides of an axis found, the cut runs along them; with one, the other side lies the ID-1
    /// size away from it; with none (a white card on the white lid), that axis stays as it was.
    static func registered(_ quad: Quad, in image: ScanImage, millimetre: Double, profile: ScannerProfile = .hpOfficeJet5200) -> Quad {
        guard let map = GrayMap(image) else { return quad }
        let reach = ScanTuning.registrationMillimetres * millimetre, cornerSkip = 4 * millimetre
        // First the turn: each side found gives the card's angle against the outline's.
        func fit(_ side: OutlineSide) -> EdgeProfile.SideFit? {
            EdgeProfile.sideFit(
                in: map, side: (side.start, side.end), outward: side.outward, reach: reach, cornerSkip: cornerSkip,
                step: profile.edgeStep
            )
        }
        var outline = quad
        let turns = sides(of: outline).compactMap { side -> Double? in
            // A turn by δ (counter-clockwise) moves the edge out by δ × (outward · along turned a quarter left) per pixel.
            let lean = side.outward.dx * -side.along.dy + side.outward.dy * side.along.dx
            return fit(side).map { $0.slope / lean }
        }
        if !turns.isEmpty {
            let turn = turns.sorted()[turns.count / 2] * 180 / .pi
            outline = outline.turned(by: max(-ScanTuning.registrationDegrees, min(ScanTuning.registrationDegrees, turn)))
        }
        // Then the place.
        let offsets = sides(of: outline).map { fit($0)?.offset }
        let centre = CGPoint(x: (outline.topLeft.x + outline.bottomRight.x) / 2, y: (outline.topLeft.y + outline.bottomRight.y) / 2)
        let right = unit(from: outline.topLeft, to: outline.topRight), down = unit(from: outline.topLeft, to: outline.bottomLeft)
        let width = hypot(outline.topRight.x - outline.topLeft.x, outline.topRight.y - outline.topLeft.y)
        let height = hypot(outline.bottomLeft.x - outline.topLeft.x, outline.bottomLeft.y - outline.topLeft.y)
        let tolerance = profile.sizeTolerance
        let (minX, maxX) = edges(near: -width / 2, far: width / 2, found: (offsets[2], offsets[3]), size: width, tolerance: tolerance)
        let (minY, maxY) = edges(near: -height / 2, far: height / 2, found: (offsets[0], offsets[1]), size: height, tolerance: tolerance)
        func corner(_ across: Double, _ along: Double) -> CGPoint {
            CGPoint(x: centre.x + right.dx * across + down.dx * along, y: centre.y + right.dy * across + down.dy * along)
        }
        return Quad(topLeft: corner(minX, minY), topRight: corner(maxX, minY),
                    bottomLeft: corner(minX, maxY), bottomRight: corner(maxX, maxY))
    }

    /// One side of an outline, with its direction and outward normal.
    private struct OutlineSide {
        let start: CGPoint, end: CGPoint, along: CGVector, outward: CGVector
    }

    /// The outline's top, bottom, left and right sides.
    private static func sides(of quad: Quad) -> [OutlineSide] {
        let right = unit(from: quad.topLeft, to: quad.topRight), down = unit(from: quad.topLeft, to: quad.bottomLeft)
        let upward = CGVector(dx: -down.dx, dy: -down.dy), left = CGVector(dx: -right.dx, dy: -right.dy)
        return [OutlineSide(start: quad.topLeft, end: quad.topRight, along: right, outward: upward),
                OutlineSide(start: quad.bottomLeft, end: quad.bottomRight, along: right, outward: down),
                OutlineSide(start: quad.topLeft, end: quad.bottomLeft, along: down, outward: left),
                OutlineSide(start: quad.topRight, end: quad.bottomRight, along: down, outward: right)]
    }

    /// The two edges of one axis (positions from the centre) from the outline's edges and how far out each real edge
    /// was found. Both found and close to the card's size: both used. Otherwise the one found anchors the other.
    private static func edges(
        near: Double, far: Double, found: (near: Double?, far: Double?), size: Double, tolerance: Double
    ) -> (Double, Double) {
        let (nearOffset, farOffset) = found
        let measuredNear = nearOffset.map { near - $0 }, measuredFar = farOffset.map { far + $0 }
        switch (measuredNear, measuredFar) {
        case let (low?, high?) where abs((high - low) - size) <= size * tolerance:
            return (low, high)
        case let (low?, high?):
            // Disagreeing with the card's size: trust the side that moved least.
            return abs(nearOffset ?? 0) <= abs(farOffset ?? 0) ? (low, low + size) : (high - size, high)
        case let (low?, nil): return (low, low + size)
        case let (nil, high?): return (high - size, high)
        case (nil, nil): return (near, far)
        }
    }

    private static func unit(from start: CGPoint, to end: CGPoint) -> CGVector {
        let length = max(hypot(end.x - start.x, end.y - start.y), 1)
        return CGVector(dx: (end.x - start.x) / length, dy: (end.y - start.y) / length)
    }

    /// Gray levels of an image, read at Core Image points (y up) with bilinear interpolation.
    struct GrayMap {
        let width: Int, height: Int
        let gray: [UInt8]

        init?(_ image: ScanImage) {
            let width = image.cgImage.width, height = image.cgImage.height
            var gray = [UInt8](repeating: 255, count: width * height)
            let drawn = gray.withUnsafeMutableBytes { bytes -> Bool in
                guard let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
                ) else { return false }
                context.draw(image.cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { return nil }
            (self.width, self.height, self.gray) = (width, height, gray)
        }

        /// Pixel centres sit at half pixels; nil outside the image.
        func level(_ point: CGPoint) -> Double? {
            let x = point.x - 0.5, y = Double(height) - point.y - 0.5
            let left = Int(x.rounded(.down)), top = Int(y.rounded(.down))
            guard left >= 0, top >= 0, left + 1 < width, top + 1 < height else { return nil }
            let spanX = x - Double(left), spanY = y - Double(top)
            func value(_ column: Int, _ row: Int) -> Double { Double(gray[row * width + column]) }
            let upper = value(left, top) * (1 - spanX) + value(left + 1, top) * spanX
            let lower = value(left, top + 1) * (1 - spanX) + value(left + 1, top + 1) * spanX
            return upper * (1 - spanY) + lower * spanY
        }
    }
}

/// Where a card's edge lies across one side of its outline.
enum EdgeProfile {
    /// The line a card's edge makes across one side of its outline: how far out from the side's middle it lies
    /// (pixels along `outward`) and how much further out it gets per pixel along the side.
    struct SideFit {
        let offset: Double
        let slope: Double
    }

    /// The card's edge along a side, from profiles every few pixels along it (rounded corners left out); nil unless
    /// `ScanTuning.registrationMinimumSupport` of the profiles, and `registrationAgreeingShare` of the edges found,
    /// lie within `ScanTuning.registrationAgreement` pixels of one line.
    static func sideFit(
        in map: Deskew.GrayMap, side: (start: CGPoint, end: CGPoint), outward: CGVector, reach: Double, cornerSkip: Double,
        step: Double = ScanTuning.registrationStep
    ) -> SideFit? {
        let (start, end) = side
        let length = hypot(end.x - start.x, end.y - start.y)
        let along = CGVector(dx: (end.x - start.x) / max(length, 1), dy: (end.y - start.y) / max(length, 1))
        let spacing = max(1, (length - 2 * cornerSkip) / Double(ScanTuning.registrationProfiles))
        // Positions from the side's middle, and how far out the edge lies there.
        var points: [(position: Double, offset: Double)] = []
        var profiles = 0
        for distance in stride(from: cornerSkip, to: length - cornerSkip, by: spacing) {
            let base = CGPoint(x: start.x + along.dx * distance, y: start.y + along.dy * distance)
            // From the outside in, every half pixel.
            let offsets = stride(from: reach, through: -reach, by: -0.5).map { $0 }
            let values = offsets.compactMap { offset in
                map.level(CGPoint(x: base.x + outward.dx * offset, y: base.y + outward.dy * offset))
            }
            guard values.count == offsets.count else { continue }
            profiles += 1
            if let index = edgeIndex(in: values, step: step) { points.append((distance - length / 2, reach - index * 0.5)) }
        }
        guard profiles > 0, points.count >= 2 else { return nil }
        // Theil-Sen: the median slope between points well apart, then the median intercept.
        var slopes: [Double] = []
        for first in points.indices {
            for second in points.indices where second > first && abs(points[second].position - points[first].position) > length / 4 {
                slopes.append((points[second].offset - points[first].offset) / (points[second].position - points[first].position))
            }
        }
        let slope = slopes.isEmpty ? 0 : slopes.sorted()[slopes.count / 2]
        let intercepts = points.map { $0.offset - slope * $0.position }.sorted()
        let intercept = intercepts[intercepts.count / 2]
        let agreeing = points.filter { abs($0.offset - slope * $0.position - intercept) <= ScanTuning.registrationAgreement }
        // Part of a side can be white print on a white lid, with no edge to see: most of the edges found must agree,
        // and they must cover enough of the side.
        guard Double(agreeing.count) >= ScanTuning.registrationMinimumSupport * Double(profiles),
              Double(agreeing.count) >= ScanTuning.registrationAgreeingShare * Double(points.count) else { return nil }
        // Least squares through the agreeing points.
        let count = Double(agreeing.count)
        let meanPosition = agreeing.map(\.position).reduce(0, +) / count, meanOffset = agreeing.map(\.offset).reduce(0, +) / count
        let spread = agreeing.map { ($0.position - meanPosition) * ($0.position - meanPosition) }.reduce(0, +)
        let fitted = spread > 0
            ? agreeing.map { ($0.position - meanPosition) * ($0.offset - meanOffset) }.reduce(0, +) / spread : slope
        return SideFit(offset: meanOffset - fitted * meanPosition, slope: fitted)
    }

    /// The card's edge in a profile read from the outside in (half-pixel steps), as a fractional index: the first
    /// steep fall in brightness, or past a line of shadow (fall, rise within 8 px, fall) the second fall.
    static func edgeIndex(in values: [Double], step: Double = ScanTuning.registrationStep) -> Double? {
        // Slope per pixel over one pixel (two half steps), positive where it gets darker going in.
        let fall = values.indices.map { index in
            index < 1 || index > values.count - 2 ? 0 : (values[index - 1] - values[index + 1])
        }
        let steep = step
        func peaks(_ sign: Double) -> [Int] {
            fall.indices.dropFirst().dropLast().filter { index in
                let size = sign * fall[index]
                return size >= steep && size >= sign * fall[index - 1] && size > sign * fall[index + 1]
            }
        }
        let falls = peaks(1), rises = peaks(-1)
        guard let first = falls.first else { return nil }
        var chosen = first
        let band = Int(ScanTuning.shadowLinePixels * 2)
        if let rise = rises.first(where: { $0 > first && $0 - first <= band && -fall[$0] >= fall[first] / 2 }),
           let next = falls.first(where: { $0 > rise && $0 - rise <= band }) {
            chosen = next
        }
        // Vertex of the parabola through the peak and its neighbours.
        let (before, peak, after) = (fall[chosen - 1], fall[chosen], fall[chosen + 1])
        let curvature = before - 2 * peak + after
        return Double(chosen) + (curvature == 0 ? 0 : (before - after) / (2 * curvature))
    }
}

extension Deskew.Quad {
    /// This quad turned about its centre by `degrees` (counter-clockwise in Core Image space).
    func turned(by degrees: Double) -> Self {
        let centre = CGPoint(x: (topLeft.x + bottomRight.x) / 2, y: (topLeft.y + bottomRight.y) / 2)
        let angle = degrees * .pi / 180, cosine = cos(angle), sine = sin(angle)
        func turn(_ point: CGPoint) -> CGPoint {
            let x = point.x - centre.x, y = point.y - centre.y
            return CGPoint(x: centre.x + x * cosine - y * sine, y: centre.y + x * sine + y * cosine)
        }
        return Self(topLeft: turn(topLeft), topRight: turn(topRight), bottomLeft: turn(bottomLeft), bottomRight: turn(bottomRight))
    }
}
