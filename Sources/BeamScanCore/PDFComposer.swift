import CoreGraphics
import CoreText
import Foundation

public enum PDFComposerError: LocalizedError {
    case cannotCreate, cannotEncode

    public var errorDescription: String? {
        switch self {
        case .cannotCreate: loc("The PDF could not be written. Choose another folder.")
        case .cannotEncode: loc("The image could not be prepared for the PDF.")
        }
    }
}

/// Upper bound for the finished PDF; JPEG quality (and, if needed, resolution) is chosen to fit.
public enum FileSizeLimit: Int, CaseIterable, Identifiable, Sendable {
    case none = 0
    case oneMB = 1_000_000
    case twoMB = 2_000_000
    case fiveMB = 5_000_000

    public var id: Self { self }
    public var title: String { self == .none ? loc("Unlimited (best quality)") : loc("Up to \(rawValue / 1_000_000) MB") }
}

public enum PDFComposer {
    private static let pointsPerMillimetre = Units.pointsPerInch / Units.millimetresPerInch
    /// Room left for the PDF structure itself (objects, xref, metadata).
    private static let overheadBytes = 16_000
    /// An image whose best-quality JPEG exceeds its budget this many times over is downscaled before the search.
    private static let prescaleOverBudgetFactor = 4
    /// Bisection steps when searching for the highest JPEG quality that fits.
    private static let qualitySearchSteps = 6
    /// Bisection steps when searching for the largest scale that fits.
    private static let scaleSearchSteps = 7
    /// JPEG quality used while searching for a scale that fits.
    private static let scaleSearchQuality = 0.85

    /// Writes a single page with each image drawn into its frame (millimetres, top-left origin).
    /// Searchable output performs blocking Vision work; call on ImageProcessor's dispatch queue.
    public static func write(
        _ images: [ScanImage], layout: PageLayout, to url: URL, limit: FileSizeLimit = .none, searchable: Bool = false,
        grayscale: Bool = false, password: String = "", watermark: String = ""
    ) throws {
        try write(pages: [(images, layout)], to: url, limit: limit, searchable: searchable, grayscale: grayscale, password: password,
                  watermark: watermark)
    }

    /// Writes one PDF page per entry; the size limit applies to the whole file. `grayscale` embeds single-channel
    /// images; a non-empty `password` encrypts the file (it opens only with it). A non-empty `watermark` is burned into
    /// every image before encoding; the OCR text layer is read from the clean image, so it never contains the mark.
    public static func write(
        pages: [(images: [ScanImage], layout: PageLayout)], to url: URL, limit: FileSizeLimit = .none, searchable: Bool = false,
        grayscale: Bool = false, password: String = "", watermark: String = ""
    ) throws {
        guard let first = pages.first?.layout else { throw PDFComposerError.cannotCreate }
        var mediaBox = CGRect(
            x: 0, y: 0,
            width: first.page.width * pointsPerMillimetre, height: first.page.height * pointsPerMillimetre
        )
        let encryption: CFDictionary? = password.isEmpty ? nil : [
            kCGPDFContextUserPassword: password, kCGPDFContextOwnerPassword: password,
            // The default is 40 bits; 128 is the most CGPDFContext allows.
            kCGPDFContextEncryptionKeyLength: 128
        ] as CFDictionary
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, encryption) else { throw PDFComposerError.cannotCreate }
        defer { context.closePDF() }
        let totalPixels = pages.flatMap(\.images).map { $0.pixelSize.width * $0.pixelSize.height }.reduce(0, +)
        // Each side gets a share of the budget proportional to its pixel count.
        let budget: (ScanImage) -> Int? = { image in
            guard limit != .none else { return nil }
            let share = image.pixelSize.width * image.pixelSize.height / max(totalPixels, 1)
            return Int(Double(limit.rawValue - overheadBytes) * share)
        }
        let jpeg: (ScanImage) -> Data? = { image in
            // Never fall back to the clean image: an unmarked copy is exactly what the watermark is meant to prevent.
            guard let marked = watermark.isEmpty ? image : image.watermarked(watermark) else { return nil }
            return encode(marked, budget: budget(image), grayscale: grayscale)
        }
        for page in pages {
            try draw(page, into: context, jpeg: jpeg, searchable: searchable)
        }
    }

    private static func draw(
        _ page: (images: [ScanImage], layout: PageLayout), into context: CGContext,
        jpeg: (ScanImage) -> Data?, searchable: Bool
    ) throws {
        let (images, layout) = page
        var mediaBox = CGRect(
            x: 0, y: 0, width: layout.page.width * pointsPerMillimetre, height: layout.page.height * pointsPerMillimetre
        )
        let box = Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)
        context.beginPDFPage([kCGPDFContextMediaBox: box] as CFDictionary)
        for (image, frame) in zip(images, layout.frames) {
            guard
                let jpeg = jpeg(image),
                let provider = CGDataProvider(data: jpeg as CFData),
                let embedded = CGImage(
                    jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
                )
            else { throw PDFComposerError.cannotEncode }
            let rect = CGRect(
                x: frame.minX * pointsPerMillimetre,
                y: (layout.page.height - frame.maxY) * pointsPerMillimetre,
                width: frame.width * pointsPerMillimetre,
                height: frame.height * pointsPerMillimetre
            )
            context.draw(embedded, in: rect)
            if searchable {
                // OCR failure must never prevent saving the scanned image.
                let lines = (try? DocumentRecognition.recognizedLines(image)) ?? []
                drawText(lines, in: rect, into: context)
            }
        }
        context.endPDFPage()
    }

    private static func drawText(
        _ lines: [DocumentRecognition.TextLine], in frame: CGRect, into context: CGContext
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
        for recognized in lines {
            let box = recognized.boundingBox
            let target = CGRect(x: frame.minX + box.minX * frame.width, y: frame.minY + box.minY * frame.height,
                                width: box.width * frame.width, height: box.height * frame.height)
            let text = NSAttributedString(string: recognized.text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font
            ])
            let line = CTLineCreateWithAttributedString(text)
            let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
            guard bounds.width > 0, bounds.height > 0, target.width > 0, target.height > 0 else { continue }
            context.saveGState()
            context.translateBy(x: target.minX, y: target.minY)
            context.scaleBy(x: target.width / bounds.width, y: target.height / bounds.height)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: -bounds.minX, y: -bounds.minY)
            context.setTextDrawingMode(.invisible)
            CTLineDraw(line, context)
            context.restoreGState()
        }
    }

    /// Highest JPEG quality that fits `budget`; scales the image down only when even low quality is too big.
    /// `grayscale` encodes a single-channel JPEG; the image is converted again after each scaling, which draws in RGB.
    static func encode(_ image: ScanImage, budget: Int?, grayscale: Bool = false, prescaled: Bool = false) -> Data? {
        guard !grayscale || (image.cgImage.colorSpace?.model == .monochrome && image.cgImage.alphaInfo == .none) else {
            return image.grayscale().flatMap { encode($0, budget: budget, grayscale: true, prescaled: prescaled) }
        }
        let best = 0.95, floor = 0.6
        guard let budget, let top = image.jpegData(quality: best), top.count > budget else {
            return image.jpegData(quality: best)
        }
        // Far over budget: search on a downscaled copy instead of re-encoding the full-size image many times.
        if !prescaled, top.count > budget * prescaleOverBudgetFactor,
           let small = image.scaled(by: (Double(budget * prescaleOverBudgetFactor) / Double(top.count)).squareRoot()) {
            return encode(small, budget: budget, grayscale: grayscale, prescaled: true)
        }
        if let low = image.jpegData(quality: floor), low.count <= budget {
            var (fits, fitsData, fails) = (floor, low, best)
            for _ in 0..<qualitySearchSteps {
                let mid = (fits + fails) / 2
                guard let data = image.jpegData(quality: mid) else { break }
                if data.count <= budget { (fits, fitsData) = (mid, data) } else { fails = mid }
            }
            return fitsData
        }
        // Too large even at the quality floor: find the largest scale that fits at a good quality.
        var (fits, fitted, fails) = (0.0, ScanImage?.none, 1.0)
        for _ in 0..<scaleSearchSteps {
            let factor = fits == 0 ? fails / 2 : (fits + fails) / 2
            guard let scaled = image.scaled(by: factor), let data = scaled.jpegData(quality: scaleSearchQuality) else { return nil }
            if data.count <= budget { (fits, fitted) = (factor, scaled) } else { fails = factor }
        }
        // Then spend what is left of the budget on quality.
        return fitted.flatMap { encode($0, budget: budget, grayscale: grayscale) }
    }
}
