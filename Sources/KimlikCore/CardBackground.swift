import CoreGraphics
import Foundation

extension Deskew {
    /// Makes the lid around a cut-out card transparent: the strip of about `margin` pixels left around it so its
    /// edge is not shaved off, and the corners outside the card's own rounding. The card's size does not change; on
    /// a page the transparent part is paper white.
    /// - Each side is cleared up to where the card really starts (the first pixel that is not lid, as the median of
    ///   lines across the middle of that side), since the measured outline can be a pixel or two off.
    /// - The corner radius is measured on each card, not assumed: along a corner's diagonal the card starts
    ///   r × (1 − 1/√2) in, which gives r.
    /// `knownCorner` (pixels) is given for a card cut at its standard size: then the card is exactly the image less
    /// the margin, with that rounding, and nothing is searched for.
    static func clearingLid(around image: ScanImage, margin: Double, knownCorner: Double? = nil) -> ScanImage? {
        let width = image.cgImage.width, height = image.cgImage.height
        let inset = Int(margin.rounded(.down))
        guard inset >= 1, width > 4 * inset, height > 4 * inset else { return nil }
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return nil }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(image.cgImage, in: full)
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height * 4)
        func gray(_ x: Int, _ y: Int) -> UInt8 {
            let index = (y * width + x) * 4
            return UInt8((Int(pixels[index]) + Int(pixels[index + 1]) + Int(pixels[index + 2])) / 3)
        }

        let lid = ringMedian(width: width, height: height, inset: inset, gray: gray)
        func isCard(_ x: Int, _ y: Int) -> Bool {
            ScanTuning.isMark(gray(x, y), lid: lid, threshold: ScanTuning.silhouetteThreshold)
        }

        // How far in the card starts on one side: the median over lines across the middle 60 % of that side,
        // looking no further than the margin plus 2 mm. Nothing found keeps the margin.
        let reach = min(inset + Int(2 * image.dpi / Units.millimetresPerInch), min(width, height) / 4)
        func depth(lines: [Int], pixel: (Int, Int) -> (Int, Int)) -> Int {
            let found = lines.compactMap { line in (0..<reach).first { step in let (x, y) = pixel(line, step); return isCard(x, y) } }
                .sorted()
            return found.isEmpty ? inset : found[found.count / 2]
        }
        let columns = Array(stride(from: width / 5, to: 4 * width / 5, by: max(1, width / 25)))
        let rows = Array(stride(from: height / 5, to: 4 * height / 5, by: max(1, height / 25)))
        // Bitmap row 0 is the top of the image.
        let top = depth(lines: columns) { x, step in (x, step) }
        let bottom = depth(lines: columns) { x, step in (x, height - 1 - step) }
        let left = depth(lines: rows) { y, step in (step, y) }
        let right = depth(lines: rows) { y, step in (width - 1 - step, y) }
        let card = knownCorner.map { _ in full.insetBy(dx: margin, dy: margin) }
            ?? CGRect(x: left, y: top, width: width - left - right, height: height - top - bottom)
        guard card.width > Double(width) / 2, card.height > Double(height) / 2 else { return nil }

        // Each corner's radius from where the card starts along its diagonal; a corner where nothing is found
        // within the largest plausible rounding (pale card on a pale lid) does not count.
        let largest = Int(min(card.width, card.height) / 2 * (1 - 1 / 2.squareRoot()))
        let corners = [(left, top, 1, 1), (width - 1 - right, top, -1, 1),
                       (left, height - 1 - bottom, 1, -1), (width - 1 - right, height - 1 - bottom, -1, -1)]
        let radii: [Double] = corners.compactMap { x, y, stepX, stepY in
            (0...largest).first { isCard(x + stepX * $0, y + stepY * $0) }.map { Double($0) / (1 - 1 / 2.squareRoot()) }
        }.sorted()
        // Pale print in a corner reads as lid, which made the rounding far too big and cut the corner off.
        let largestRounding = CardGeometry.largestCornerRadius * image.dpi / Units.millimetresPerInch
        let radius = knownCorner ?? min(radii.isEmpty ? 0 : radii[radii.count / 2], largestRounding)

        let outside = CGMutablePath()
        outside.addRect(full)
        outside.addRoundedRect(in: card, cornerWidth: radius, cornerHeight: radius)
        context.setBlendMode(.clear)
        context.addPath(outside)
        context.fillPath(using: .evenOdd)
        guard let cleared = context.makeImage() else { return nil }
        return ScanImage(cgImage: cleared, dpi: image.dpi)
    }

    /// The lid's level: the median of the strip of `inset` pixels the margin left around the card.
    private static func ringMedian(width: Int, height: Int, inset: Int, gray: (Int, Int) -> UInt8) -> UInt8 {
        var ring: [UInt8] = []
        for y in 0..<height where y < inset || y >= height - inset {
            for x in stride(from: 0, to: width, by: 2) { ring.append(gray(x, y)) }
        }
        for x in 0..<width where x < inset || x >= width - inset {
            for y in stride(from: inset, to: height - inset, by: 2) { ring.append(gray(x, y)) }
        }
        ring.sort()
        return ring[ring.count / 2]
    }
}
