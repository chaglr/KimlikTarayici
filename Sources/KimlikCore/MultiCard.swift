import CoreGraphics
import Foundation

/// Several cards on the glass at once: find each one in the preview, scan them in one pass, cut them apart.
public enum MultiCard {
    /// Every card-sized object in a whole-glass preview, as pixel rectangles (top-left origin) in reading
    /// order: top to bottom, and left to right within a row. Dust and small marks are ignored.
    public static func detectCards(in preview: ScanImage) -> [CGRect] {
        guard let shape = Deskew.silhouette(of: preview) else { return [] }
        return cards(in: shape, preview: preview)
    }

    /// `detectCards` for an already computed silhouette of `preview`.
    static func cards(in shape: Deskew.Silhouette, preview: ScanImage) -> [CGRect] {
        let pixelsPerMillimetre = Units.pixelsPerMillimetre(dpi: preview.dpi) * shape.scale
        // A quarter of an ID-1 card: smaller than any document, far larger than dust or a hair.
        let minimum = Int(
            saturating: CardGeometry.id1LongSide * CardGeometry.id1ShortSide * pixelsPerMillimetre * pixelsPerMillimetre
                * CardGeometry.minimumAreaShare
        )
        return readingOrder(blobBounds(in: shape, preview: preview, minimumWeight: minimum))
    }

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
                x: Double(box.minX) / shape.scale, y: Double(box.minY) / shape.scale,
                width: Double(box.maxX - box.minX + 1) / shape.scale, height: Double(box.maxY - box.minY + 1) / shape.scale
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
        paddingMillimetres: Double = ScanTuning.multiCardCropPaddingMillimetres
    ) -> [ScanImage] {
        let factor = scan.dpi / previewDPI
        let origin = CGPoint(x: region.minX * scan.dpi / Units.esclUnitsPerInch, y: region.minY * scan.dpi / Units.esclUnitsPerInch)
        let pad = paddingMillimetres * scan.dpi / Units.millimetresPerInch
        let bounds = CGRect(origin: .zero, size: scan.pixelSize)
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
