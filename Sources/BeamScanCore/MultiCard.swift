import CoreGraphics
import Foundation

/// Several cards on the glass at once: find each one in the preview, scan them in one pass, cut them apart.
public enum MultiCard {
    /// Every card-sized object in a whole-glass preview, as pixel rectangles (top-left origin) in reading
    /// order: top to bottom, and left to right within a row. Dust and small marks are ignored.
    public static func detectCards(in preview: ScanImage, profile: ScannerProfile = .hpOfficeJet5200) -> [CGRect] {
        // The detection is tuned for glass previews near 75 dpi. A 300 dpi page is measured at a lower
        // resolution and the rectangles are scaled back to the original pixels.
        let factor = min(1, CardGeometry.detectionDPI / preview.dpi)
        let working = factor < 1 ? darkestDownscale(preview, factor: factor) : preview
        guard let working, let shape = AutoCrop.glassSilhouette(of: working, profile: profile) else { return [] }
        let rects = cards(in: shape, preview: working, fit: profile.id1FitMillimetres)
        guard factor < 1 else { return rects }
        return rects.map { CGRect(x: $0.minX / factor, y: $0.minY / factor, width: $0.width / factor, height: $0.height / factor) }
    }

    /// The cards on a page as (front, back) pairs, in reading order. Cards are taken in reading order and grouped
    /// in twos: the first is the front, the second its back. A page with an odd card out keeps it as a front.
    /// Detections that cover the same area as an earlier one are dropped, so one card is never added twice.
    /// `detection` is the same page at a lower resolution (see `ImageLoadResult.detectionPages`); the
    /// rectangles are returned in the page's own pixels.
    public static func cardSides(
        in page: ScanImage, detection: ScanImage? = nil
    ) -> [(front: CGRect, back: CGRect?)] {
        let source = detection ?? page
        let scale = Double(page.cgImage.width) / Double(source.cgImage.width)
        func toPage(_ rect: CGRect) -> CGRect {
            CGRect(x: rect.minX * scale, y: rect.minY * scale, width: rect.width * scale, height: rect.height * scale)
        }
        return pairSides(distinct(detectCards(in: source))).map { side in
            (front: toPage(side.front), back: side.back.map(toPage))
        }
    }

    /// Groups rectangles (already in reading order) into front and back pairs.
    static func pairSides(_ rects: [CGRect]) -> [(front: CGRect, back: CGRect?)] {
        stride(from: 0, to: rects.count, by: 2).map { index in
            (front: rects[index], back: index + 1 < rects.count ? rects[index + 1] : nil)
        }
    }

    /// Keeps the first of every group of rectangles that overlap heavily (same card detected twice).
    static func distinct(_ rects: [CGRect]) -> [CGRect] {
        var kept: [CGRect] = []
        for rect in rects where !kept.contains(where: { overlapShare($0, rect) > 0.5 }) {
            kept.append(rect)
        }
        return kept
    }

    /// Intersection over union of two rectangles, 0 when they do not touch.
    static func overlapShare(_ first: CGRect, _ second: CGRect) -> Double {
        let intersection = first.intersection(second)
        guard !intersection.isNull else { return 0 }
        let union = first.union(second)
        let unionArea = union.width * union.height
        guard unionArea > 0 else { return 0 }
        return Double(intersection.width * intersection.height / unionArea)
    }

    /// Shrinks a page for detection by keeping the darkest pixel of every block. Averaging would wash out the
    /// thin, pale print of an ID card; the darkest pixel keeps it.
    static func darkestDownscale(_ image: ScanImage, factor: Double) -> ScanImage? {
        let width = image.cgImage.width, height = image.cgImage.height
        let gray = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: gray, bitmapInfo: CGImageAlphaInfo.none.rawValue
        ), let source = context.data?.bindMemory(to: UInt8.self, capacity: width * height) else { return nil }
        // Transparent pixels (a PNG background) read as paper white, not as black ink.
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.draw(image.cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        let outWidth = max(1, Int(Double(width) * factor)), outHeight = max(1, Int(Double(height) * factor))
        let stepX = Double(width) / Double(outWidth), stepY = Double(height) / Double(outHeight)
        var out = [UInt8](repeating: 255, count: outWidth * outHeight)
        for row in 0..<outHeight {
            let top = Int(Double(row) * stepY), bottom = max(top + 1, min(height, Int(Double(row + 1) * stepY)))
            for column in 0..<outWidth {
                let left = Int(Double(column) * stepX), right = max(left + 1, min(width, Int(Double(column + 1) * stepX)))
                var darkest: UInt8 = 255
                for y in top..<bottom {
                    for x in left..<right { darkest = min(darkest, source[y * width + x]) }
                }
                out[row * outWidth + column] = darkest
            }
        }
        guard let provider = CGDataProvider(data: Data(out) as CFData),
              let cgImage = CGImage(
                  width: outWidth, height: outHeight, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: outWidth,
                  space: gray, bitmapInfo: CGBitmapInfo(), provider: provider, decode: nil,
                  shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return ScanImage(cgImage: cgImage, dpi: image.dpi * Double(outWidth) / Double(width))
    }

    /// `detectCards` for an already computed silhouette of `preview`.
    /// A card on white paper is often only print and a photo, so its ink can cover little of the card. A blob
    /// therefore counts by the area its box covers (a quarter of a card), and only needs a trace of ink to
    /// tell it from a bare outline; dust has neither.
    static func cards(in shape: Deskew.Silhouette, preview: ScanImage, fit: Double = CardGeometry.id1FitMillimetres) -> [CGRect] {
        let cardArea = CardGeometry.id1LongSide * CardGeometry.id1ShortSide
        let pixelsPerMillimetre = Units.pixelsPerMillimetre(dpi: preview.dpi)
        let previewCardArea = cardArea * pixelsPerMillimetre * pixelsPerMillimetre
        let minimumInk = Int(saturating: cardArea * pixelsPerMillimetre * pixelsPerMillimetre * shape.scale * shape.scale
            * CardGeometry.minimumInkShare)
        let boxes = mergedFragments(blobBounds(in: shape, preview: preview, minimumWeight: minimumInk), dpi: preview.dpi, fit: fit)
            .filter { Double($0.width * $0.height) >= previewCardArea * CardGeometry.minimumAreaShare }
        return readingOrder(boxes)
    }

    /// A white card on the white lid has no silhouette of its own: only its print shows, in separate lines of text.
    /// Boxes closer than `fragmentGapMillimetres` are joined while the joined box still fits an ID-1 card, so the
    /// lines of one card become one card and two neighbouring cards never do.
    /// shortcut: a white card lying askew has a box larger than ID-1 and stays in pieces; measure the quad if that bites.
    static func mergedFragments(_ boxes: [CGRect], dpi: Double, fit: Double = CardGeometry.id1FitMillimetres) -> [CGRect] {
        let millimetre = Units.pixelsPerMillimetre(dpi: dpi)
        let gap = fragmentGapMillimetres * millimetre
        // A white card's outline can show as a blob of its own with its print as separate blobs inside it. That
        // outline can be just over ID-1 with the padding, so the print would not join it and would grow into a
        // second card on top of it: drop it up front.
        let outer = boxes.filter { box in
            !boxes.contains { other in other != box && other.contains(box.insetBy(dx: millimetre, dy: millimetre)) }
        }
        var merged = outer.map { (box: $0, pieces: 1) }
        var joined = true
        while joined {
            joined = false
            outer: for first in merged.indices {
                for second in merged.indices where second > first {
                    let union = merged[first].box.union(merged[second].box)
                    guard merged[first].box.insetBy(dx: -gap / 2, dy: -gap / 2)
                        .intersects(merged[second].box.insetBy(dx: -gap / 2, dy: -gap / 2)),
                          fitsID1(union, millimetre: millimetre, fit: fit) else { continue }
                    merged[first] = (union, merged[first].pieces + merged[second].pieces)
                    merged.remove(at: second)
                    joined = true
                    break outer
                }
            }
        }
        // The print stops short of a white card's edges, which the preview does not show: give its crop the room of a
        // whole card around the print.
        let room = 2 * ScanTuning.detectionPaddingMillimetres + fit
        let long = (CardGeometry.id1LongSide + room) * millimetre, short = (CardGeometry.id1ShortSide + room) * millimetre
        return merged.map { box, pieces in
            guard pieces > 1 else { return box }
            let (width, height) = box.width >= box.height ? (long, short) : (short, long)
            return box.insetBy(dx: -max(0, width - box.width) / 2, dy: -max(0, height - box.height) / 2)
        }
    }

    /// Whether an upright box (detection padding and the ID-1 fit tolerance allowed) holds no more than one ID-1 card.
    static func fitsID1(_ rect: CGRect, millimetre: Double, fit: Double = CardGeometry.id1FitMillimetres) -> Bool {
        let room = 2 * ScanTuning.detectionPaddingMillimetres + fit
        return max(rect.width, rect.height) <= (CardGeometry.id1LongSide + room) * millimetre
            && min(rect.width, rect.height) <= (CardGeometry.id1ShortSide + room) * millimetre
    }

    /// Widest blank between two lines of print on one card that is still bridged.
    static let fragmentGapMillimetres = 8.0

    /// Bounding boxes (preview pixels, top-left origin, padded by `ScanTuning.detectionPaddingMillimetres`) of
    /// every blob with at least `minimumWeight` silhouette pixels, in no particular order.
    static func blobBounds(in shape: Deskew.Silhouette, preview: ScanImage, minimumWeight: Int) -> [CGRect] {
        let kept = shape.blobSizes.indices.filter { shape.blobSizes[$0] >= minimumWeight }.map { Int32($0 + 1) }
        guard !kept.isEmpty else { return [] }

        struct Box { var minX = Int.max, minY = Int.max, maxX = Int.min, maxY = Int.min }
        var boxes: [Int32: Box] = [:]
        for label in kept { boxes[label] = Box() }
        for y in 0..<shape.height {
            for x in 0..<shape.width {
                let index = y * shape.width + x
                let label = shape.labels[index]
                guard shape.mask[index] == 1, var box = boxes[label] else { continue }
                box = Box(minX: min(box.minX, x), minY: min(box.minY, y), maxX: max(box.maxX, x), maxY: max(box.maxY, y))
                boxes[label] = box
            }
        }
        let pad = preview.dpi * ScanTuning.detectionPaddingMillimetres / Units.millimetresPerInch
        let bounds = CGRect(origin: .zero, size: preview.pixelSize)
        return boxes.values.map { box in
            CGRect(
                x: Double(box.minX) * shape.inverseX, y: Double(box.minY) * shape.inverseY,
                width: Double(box.maxX - box.minX + 1) * shape.inverseX, height: Double(box.maxY - box.minY + 1) * shape.inverseY
            )
            .insetBy(dx: -pad, dy: -pad).intersection(bounds)
        }
    }

    /// Top to bottom; cards whose vertical extents mostly overlap form a row and are read left to right.
    static func readingOrder(_ rects: [CGRect]) -> [CGRect] {
        var rows: [[CGRect]] = []
        for rect in rects.sorted(by: { $0.midY < $1.midY }) {
            if let last = rows.last?.last, rect.midY < last.maxY, rect.midY > last.minY {
                rows[rows.count - 1].append(rect)
            } else {
                rows.append([rect])
            }
        }
        return rows.flatMap { $0.sorted { $0.minX < $1.minX } }
    }

    /// One eSCL region (1/300 inch) covering every card plus `paddingMillimetres`, never left of or above
    /// the glass origin, so the scan's top-left corner is known exactly.
    public static func scanRegion(
        for rects: [CGRect], previewDPI: Double,
        paddingMillimetres: Double = ScanTuning.multiCardRegionPaddingMillimetres
    ) -> CGRect? {
        guard let first = rects.first else { return nil }
        let union = rects.dropFirst().reduce(first) { $0.union($1) }
        let region = ESCLClient.region(forPixelRect: union, dpi: previewDPI, paddingMillimetres: paddingMillimetres)
        let clipped = CGRect(x: max(0, region.minX), y: max(0, region.minY), width: region.maxX - max(0, region.minX),
                             height: region.maxY - max(0, region.minY))
        // The scanner gets whole units; round the origin down so it matches what is sent.
        return CGRect(x: clipped.minX.rounded(.down), y: clipped.minY.rounded(.down),
                      width: clipped.width.rounded(.up), height: clipped.height.rounded(.up))
    }

    /// Cuts each card (preview rectangles) out of a high-resolution scan of `region`, with
    /// `paddingMillimetres` of glass around it for `Deskew.extractCard` to work with.
    public static func crops(
        of rects: [CGRect], previewDPI: Double, from scan: ScanImage, region: CGRect,
        paddingMillimetres: Double = ScanTuning.multiCardCropPaddingMillimetres, profile: ScannerProfile = .hpOfficeJet5200
    ) -> [ScanImage] {
        let factor = scan.dpi / previewDPI
        let origin = CGPoint(x: region.minX * scan.dpi / Units.esclUnitsPerInch, y: region.minY * scan.dpi / Units.esclUnitsPerInch)
        let pad = paddingMillimetres * scan.dpi / Units.millimetresPerInch
        // Nothing of the glass frame along the left and top edges (where the scan's origin is known): dark on the HP
        // OfficeJet 5200, it joined a card near the edge into an outline the crop's full height.
        let frame = profile.frameMillimetres * scan.dpi / Units.millimetresPerInch
        let start = CGPoint(x: max(0, frame - origin.x), y: max(0, frame - origin.y))
        let bounds = CGRect(x: start.x, y: start.y, width: scan.pixelSize.width - start.x, height: scan.pixelSize.height - start.y)
        return rects.compactMap { rect in
            let mapped = CGRect(
                x: rect.minX * factor - origin.x, y: rect.minY * factor - origin.y,
                width: rect.width * factor, height: rect.height * factor
            )
            let area = mapped.insetBy(dx: -pad, dy: -pad).intersection(bounds).integral
            guard !area.isEmpty else { return nil }
            return scan.cropped(to: area)
        }
    }
}
