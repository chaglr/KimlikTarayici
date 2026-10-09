import CoreGraphics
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
    public static func write(
        _ images: [ScanImage], layout: PageLayout, to url: URL, limit: FileSizeLimit = .none
    ) throws {
        try write(pages: [(images, layout)], to: url, limit: limit)
    }

    /// Writes one PDF page per entry; the size limit applies to the whole file.
    public static func write(
        pages: [(images: [ScanImage], layout: PageLayout)], to url: URL, limit: FileSizeLimit = .none
    ) throws {
        guard let first = pages.first?.layout else { throw PDFComposerError.cannotCreate }
        var mediaBox = CGRect(
            x: 0, y: 0,
            width: first.page.width * pointsPerMillimetre, height: first.page.height * pointsPerMillimetre
        )
        guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else { throw PDFComposerError.cannotCreate }
        let totalPixels = pages.flatMap(\.images).map { $0.pixelSize.width * $0.pixelSize.height }.reduce(0, +)
        for page in pages {
            try draw(page.images, layout: page.layout, into: context, totalPixels: totalPixels, limit: limit)
        }
        context.closePDF()
    }

    private static func draw(
        _ images: [ScanImage], layout: PageLayout, into context: CGContext, totalPixels: Double, limit: FileSizeLimit
    ) throws {
        var mediaBox = CGRect(
            x: 0, y: 0, width: layout.page.width * pointsPerMillimetre, height: layout.page.height * pointsPerMillimetre
        )
        let box = Data(bytes: &mediaBox, count: MemoryLayout<CGRect>.size)
        context.beginPDFPage([kCGPDFContextMediaBox: box] as CFDictionary)
        for (image, frame) in zip(images, layout.frames) {
            // Each side gets a share of the budget proportional to its pixel count.
            let share = image.pixelSize.width * image.pixelSize.height / max(totalPixels, 1)
            let budget = limit == .none ? nil : Int(Double(limit.rawValue - overheadBytes) * share)
            guard
                let jpeg = encode(image, budget: budget),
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
        }
        context.endPDFPage()
    }

    /// Highest JPEG quality that fits `budget`; scales the image down only when even low quality is too big.
    static func encode(_ image: ScanImage, budget: Int?, prescaled: Bool = false) -> Data? {
        let best = 0.95, floor = 0.6
        guard let budget, let top = image.jpegData(quality: best), top.count > budget else {
            return image.jpegData(quality: best)
        }
        // Far over budget: search on a downscaled copy instead of re-encoding the full-size image many times.
        if !prescaled, top.count > budget * prescaleOverBudgetFactor,
           let small = image.scaled(by: (Double(budget * prescaleOverBudgetFactor) / Double(top.count)).squareRoot()) {
            return encode(small, budget: budget, prescaled: true)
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
        return fitted.flatMap { encode($0, budget: budget) }
    }
}
