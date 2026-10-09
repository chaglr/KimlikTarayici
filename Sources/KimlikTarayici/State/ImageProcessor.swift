import CoreGraphics
import Foundation
import KimlikCore

/// One page of the output: its layout and the images placed into `layout.frames`, in order.
struct OutputPage: Sendable {
    let layout: PageLayout
    let images: [ScanImage]
}

/// Runs blocking image work (decoding, Vision, Core Image, PDF encoding) off the main actor.
///
/// The actor executes on its own serial dispatch queue instead of Swift's shared thread pool: Vision blocks
/// its caller while it schedules its own work on that pool, so calling it from a pool thread can starve the
/// pool and deadlock. Every method checks for cancellation before (and between) expensive steps.
actor ImageProcessor {
    static let shared = ImageProcessor()
    /// Longest side in pixels of the thumbnails kept for the rail, the batch list and the page preview.
    static let thumbnailPixels = 480

    private let queue = DispatchSerialQueue(label: "local.kimliktarayici.image-processor", qos: .userInitiated)

    nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    /// Decodes scanner output or an image/PDF file; `dpi` overrides the resolution stored in the data.
    func load(_ data: Data, dpi: Double? = nil) throws -> ScanImage {
        try Task.checkCancellation()
        return try ImageLoader.load(data, dpi: dpi)
    }

    func load(contentsOf url: URL) throws -> ScanImage {
        try Task.checkCancellation()
        return try ImageLoader.load(Data(contentsOf: url))
    }

    /// One silhouette pass over a whole-glass preview: card rectangle(s) and glass warnings.
    func analyse(_ preview: ScanImage) throws -> GlassAnalysis {
        try Task.checkCancellation()
        return AutoCrop.analyse(preview)
    }

    /// Cuts the card out of a scan; `expectedSize` is the other side's measured size, if known.
    func extractCard(from image: ScanImage, expectedSize: CGSize?) throws -> (side: SideImage, card: ExtractedCard) {
        try Task.checkCancellation()
        let card = Deskew.extractCard(from: image, expectedSize: expectedSize)
        try Task.checkCancellation()
        return (makeSide(original: image, current: card.image, cardSize: card.cardSize), card)
    }

    /// Cuts every card found in the preview (`rects`) out of a multi-card scan of `region`.
    /// `expected` holds the size each card should have (the fronts' sizes when scanning backs).
    func extractCards(
        from scan: ScanImage, rects: [CGRect], previewDPI: Double, region: CGRect, expected: [CGSize?]
    ) throws -> [(side: SideImage, card: ExtractedCard)] {
        try Task.checkCancellation()
        let crops = MultiCard.crops(of: rects, previewDPI: previewDPI, from: scan, region: region)
        return try crops.enumerated().map { index, crop in
            try extractCard(from: crop, expectedSize: index < expected.count ? expected[index] : nil)
        }
    }

    /// A side with a fresh thumbnail of `current`.
    func makeSide(original: ScanImage, current: ScanImage, cardSize: CGSize?) -> SideImage {
        SideImage(
            original: original, current: current, cardSize: cardSize,
            thumbnail: current.thumbnail(maxPixelSize: Self.thumbnailPixels)
        )
    }

    func rotated(_ side: SideImage) -> SideImage? {
        side.current.rotatedClockwise().map { makeSide(original: side.original, current: $0, cardSize: side.cardSize) }
    }

    func cropped(_ side: SideImage, to pixelRect: CGRect) -> SideImage? {
        side.current.cropped(to: pixelRect).map { makeSide(original: side.original, current: $0, cardSize: side.cardSize) }
    }

    func restored(_ side: SideImage) -> SideImage {
        makeSide(original: side.original, current: side.original, cardSize: side.cardSize)
    }

    /// The finished PDF (one page per entry) in memory, e.g. for the save panel or the print system.
    func pdfData(_ pages: [OutputPage], limit: FileSizeLimit = .none) throws -> Data {
        let url = FileManager.default.temporaryDirectory.appending(path: "idscan-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try writePDF(pages, to: url, limit: limit)
        try Task.checkCancellation()
        return try Data(contentsOf: url)
    }

    func writePDF(_ pages: [OutputPage], to url: URL, limit: FileSizeLimit = .none) throws {
        try Task.checkCancellation()
        try PDFComposer.write(pages: pages.map { ($0.images, $0.layout) }, to: url, limit: limit)
    }
}
