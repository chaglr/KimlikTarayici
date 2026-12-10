import CoreGraphics
import Foundation
import FoundationModels
import BeamScanCore
import Synchronization

/// One page of the output: its layout and the images placed into `layout.frames`, in order.
struct OutputPage: Sendable {
    let layout: PageLayout
    let images: [ScanImage]
}

/// Runs blocking image work (decoding, Vision, Core Image, PDF encoding) off the main actor.
///
/// The work runs on a private serial dispatch queue instead of Swift's shared thread pool: Vision blocks its
/// caller while it schedules its own work on that pool, so calling it from a pool thread can starve the pool
/// and deadlock. A plain queue plus a continuation is used rather than an actor with a custom
/// `DispatchSerialQueue` executor, which corrupted the main executor checks on macOS 27 (crashes in
/// `swift_task_isMainExecutorImpl` during hit-testing). Cancellation is checked before and after each job.
final class ImageProcessor: Sendable {
    static let shared = ImageProcessor()
    /// Longest side in pixels of the thumbnails kept for the rail, the batch list and the page preview.
    static let thumbnailPixels = 480
    /// A page tile grows to 400 pt wide (about 570 pt tall), so on a 2× screen 480 px was stretched and the text went
    /// soft; 1024 px covers the usual tile without scaling up (about 3 MB a page).
    static let documentThumbnailPixels = 1024

    private let queue = DispatchQueue(label: "\(AppIdentity.prefix).image-processor", qos: .userInitiated)
    /// Document recognition gets its own queue so batch OCR never delays scans, edits or exports.
    private let recognitionQueue = DispatchQueue(label: "\(AppIdentity.prefix).recognition", qos: .utility)

    /// Runs `work` on `queue` (or `target`) and hands its result back to the calling task.
    func run<T: Sendable>(
        on target: DispatchQueue? = nil, _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try Task.checkCancellation()
        let cancelled = Mutex(false)
        let result = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<T, any Error>) in
                (target ?? queue).async {
                    guard !cancelled.withLock({ $0 }) else {
                        continuation.resume(throwing: CancellationError())
                        return
                    }
                    continuation.resume(with: Result { try work() })
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
        try Task.checkCancellation()
        return result
    }

    /// `run` for quick edits that cannot fail and need no cancellation check.
    private func perform<T: Sendable>(_ work: @escaping @Sendable () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }

    /// Decodes scanner output or an image/PDF file; `dpi` overrides the resolution stored in the data.
    func load(_ data: Data, dpi: Double? = nil) async throws -> ScanImage {
        try await run { try ImageLoader.load(data, dpi: dpi) }
    }

    func documentThumbnail(_ image: ScanImage) async throws -> ScanImage? {
        try await run { ScanImage(cgImage: image.thumbnail(maxPixelSize: Self.documentThumbnailPixels), dpi: image.dpi) }
    }

    func rotateDocument(_ image: ScanImage) async throws -> ScanImage? {
        try await run { image.rotatedClockwise() }
    }

    /// Cuts `scan` along hand-placed `corners`, then turns it `turns` quarter turns clockwise: a page or photo cropped
    /// again after it was rotated keeps its rotation.
    func cut(_ scan: ScanImage, corners: [CGPoint], turns: Int) async -> ScanImage? {
        try? await run {
            var image = Deskew.cutOut(scan, corners: corners)
            for _ in 0..<turns { image = image?.rotatedClockwise() }
            return image
        }
    }

    func load(contentsOf url: URL) async throws -> ScanImage {
        try await run { try ImageLoader.load(Data(contentsOf: url)) }
    }

    /// One silhouette pass over a whole-glass preview: card rectangle(s) and glass warnings.
    func analyse(_ preview: ScanImage, profile: ScannerProfile) async throws -> GlassAnalysis {
        try await run { AutoCrop.analyse(preview, profile: profile) }
    }

    /// Cuts the card out of a scan; `expectedSize` is the other side's measured size, if known.
    func extractCard(
        from image: ScanImage, expectedSize: CGSize?, profile: ScannerProfile
    ) async throws -> (side: SideImage, card: ExtractedCard) {
        try await run { Self.extract(from: image, expectedSize: expectedSize, profile: profile) }
    }

    /// Cuts every card found in the preview (`found.rects`, at `found.previewDPI`) out of a multi-card scan of `region`.
    /// `expected` holds the size each card should have (the fronts' sizes when scanning backs).
    func extractCards(
        from scan: ScanImage, found: (rects: [CGRect], previewDPI: Double), region: CGRect, expected: [CGSize?],
        profile: ScannerProfile
    ) async throws -> [(side: SideImage, card: ExtractedCard)] {
        try await run {
            let crops = MultiCard.crops(of: found.rects, previewDPI: found.previewDPI, from: scan, region: region, profile: profile)
            return crops.enumerated().map { index, crop in
                Self.extract(
                    from: crop, expectedSize: index < expected.count ? expected[index] : nil, completesCutEdges: true, profile: profile
                )
            }
        }
    }

    private struct RecognitionCacheEntry: Sendable {
        let image: ScanImage
        let useModel: Bool
        let task: Task<CardInfo?, Never>
        let updates: RecognitionUpdates
    }
    private let recognitionCache = Mutex<[ObjectIdentifier: RecognitionCacheEntry]>([:])

    /// Entries still held: recognitions in flight, plus finished ones not yet released (tests check this).
    var cachedRecognitionCount: Int { recognitionCache.withLock { $0.count } }

    /// Builds Vision's text model in the background, so the first card is not kept waiting (`DocumentRecognition.warmUp`).
    func warmUpTextRecognition() {
        recognitionQueue.async { DocumentRecognition.warmUp() }
    }

    func cancelRecognition() {
        recognitionCache.withLock { cache in
            for entry in cache.values { entry.task.cancel() }
            cache.removeAll()
        }
    }

    func recognize(
        _ image: ScanImage, policy: RecognitionPolicy,
        report: @escaping @Sendable (RecognitionTrace) -> Void = { _ in }
    ) async -> CardInfo? {
        guard policy.recognizeDocuments else { return nil }
        let task = recognitionCache.withLock { cache in
            let key = ObjectIdentifier(image.cgImage)
            if let cached = cache[key], cached.useModel == policy.useAppleIntelligence {
                cached.updates.subscribe(report)
                return cached.task
            }
            let updates = RecognitionUpdates()
            updates.subscribe(report)
            let task = Task.detached(priority: .background) { [self] in
                defer {
                    updates.finish()
                    // Done: release the image. Only this task's own entry, never one a newer request stored.
                    recognitionCache.withLock { cache in
                        if cache[key]?.updates === updates { cache[key] = nil }
                    }
                }
                do {
                    let lines = try await run(on: recognitionQueue) {
                        try DocumentRecognition.readText(image, report: updates.send)
                    }
                    let useModel = policy.useAppleIntelligence
                        && SystemLanguageModel.default.availability == .available
                        && SystemLanguageModel.default.supportsLocale(Locale.current)
                    // A second read with language correction, only for the model: the MRZ needs the raw text.
                    let titleLines = useModel
                        ? try? await run(on: recognitionQueue) { try DocumentRecognition.recognizedLines(image).map(\.text) }
                        : nil
                    return await DocumentRecognition.recognize(
                        lines, titleLines: titleLines, useModel: useModel, trace: updates.trace, report: updates.send
                    )
                } catch {
                    var trace = updates.trace
                    if trace[.visionOCR].state == .running {
                        trace.record(.visionOCR, state: .failed, duration: trace[.visionOCR].duration)
                        updates.send(trace)
                    }
                    return nil
                }
            }
            cache[key] = RecognitionCacheEntry(image: image, useModel: policy.useAppleIntelligence, task: task, updates: updates)
            return task
        }
        return await task.value
    }

    func rotated(_ side: SideImage) async -> SideImage? {
        await perform {
            side.current.rotatedClockwise().map {
                Self.makeSide(original: side.original, current: $0, cardSize: side.cardSize, corners: side.corners)
            }
        }
    }

    /// A manual crop marks where the card is, so its size replaces the automatic measurement.
    func cropped(_ side: SideImage, to pixelRect: CGRect) async -> SideImage? {
        await perform {
            side.current.cropped(to: pixelRect).map { crop in
                let size = crop.sizeInMillimeters
                let cardSize = CGSize(width: max(size.width, size.height), height: min(size.width, size.height))
                return Self.makeSide(original: side.original, current: crop, cardSize: cardSize, corners: side.corners)
            }
        }
    }

    /// A crop by hand along four `corners` placed on the uncropped scan: tilt and perspective are taken out, the text is
    /// turned upright as after a scan, and the size becomes the measured card size.
    func cropped(_ side: SideImage, corners: [CGPoint]) async -> SideImage? {
        await perform {
            Deskew.cutOut(side.original, corners: corners).map { cut in
                let upright = TextOrientation.upright(cut).image
                let size = upright.sizeInMillimeters
                let cardSize = CGSize(width: max(size.width, size.height), height: min(size.width, size.height))
                return Self.makeSide(original: side.original, current: upright, cardSize: cardSize, corners: corners)
            }
        }
    }

    /// Black boxes over `pixelRects`; the card's place and size stay as they were. The redacted image also becomes
    /// the original, so Reset cannot bring the covered area back.
    func redacted(_ side: SideImage, _ pixelRects: [CGRect]) async -> SideImage? {
        await perform {
            side.current.redacted(pixelRects).map { Self.makeSide(original: $0, current: $0, cardSize: side.cardSize) }
        }
    }

    func restored(_ side: SideImage) async -> SideImage {
        await perform { Self.makeSide(original: side.original, current: side.original, cardSize: side.cardSize, corners: side.corners) }
    }

    /// The finished PDF (one page per entry) in memory, e.g. for the save panel or the print system.
    func pdfData(
        _ pages: [OutputPage], limit: FileSizeLimit = .none, searchable: Bool = true, grayscale: Bool = false, password: String = "",
        watermark: String = ""
    ) async throws -> Data {
        let background = await BackgroundTask(name: "PDF")
        defer { Task { await background.end() } }
        return try await run {
            let url = PrivateTemp.directory.appending(path: "\(UUID().uuidString).pdf")
            defer { try? FileManager.default.removeItem(at: url) }
            try PDFComposer.write(pages: pages.map { ($0.images, $0.layout) }, to: url, limit: limit, searchable: searchable,
                                  grayscale: grayscale, password: password, watermark: watermark)
            return try Data(contentsOf: url)
        }
    }

    func writePDF(
        _ pages: [OutputPage], to url: URL, limit: FileSizeLimit = .none, searchable: Bool = true,
        grayscale: Bool = false, password: String = "", watermark: String = ""
    ) async throws {
        let background = await BackgroundTask(name: "PDF")
        defer { Task { await background.end() } }
        try await run {
            try PDFComposer.write(pages: pages.map { ($0.images, $0.layout) }, to: url, limit: limit, searchable: searchable,
                                  grayscale: grayscale, password: password, watermark: watermark)
        }
    }

    private static func extract(
        from image: ScanImage, expectedSize: CGSize?, completesCutEdges: Bool = false, profile: ScannerProfile
    ) -> (side: SideImage, card: ExtractedCard) {
        let card = Deskew.extractCard(from: image, expectedSize: expectedSize, completesCutEdges: completesCutEdges, profile: profile)
        return (makeSide(original: image, current: card.image, cardSize: card.cardSize, corners: card.corners), card)
    }

    /// A side with a fresh thumbnail and readability check of `current`.
    private static func makeSide(original: ScanImage, current: ScanImage, cardSize: CGSize?, corners: [CGPoint]? = nil) -> SideImage {
        SideImage(
            original: original, current: current, cardSize: cardSize,
            thumbnail: current.thumbnail(maxPixelSize: thumbnailPixels), readability: Readability.issues(of: current),
            corners: corners
        )
    }
}
