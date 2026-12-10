import CoreGraphics
import CoreText
import Foundation
import ImageIO

/// A raster image together with its scan resolution, so the physical size survives crops and rotations.
public struct ScanImage: @unchecked Sendable {
    // CGImage is immutable and safe to share across threads.
    public let cgImage: CGImage
    public let dpi: Double

    /// Resolution assumed when none (or an invalid one) is given: Quartz's default of one pixel per point.
    static let fallbackDPI = Units.pointsPerInch
    /// Smallest crop, in pixels per side, worth keeping; anything thinner is a degenerate selection.
    static let minimumCropPixels = 4.0

    public init(cgImage: CGImage, dpi: Double) {
        self.cgImage = cgImage
        self.dpi = dpi.isFinite && dpi > 0 ? dpi : Self.fallbackDPI
    }

    public var pixelSize: CGSize { CGSize(width: cgImage.width, height: cgImage.height) }

    public var sizeInMillimeters: CGSize {
        let millimetre = Units.pixelsPerMillimetre(dpi: dpi)
        return CGSize(width: Double(cgImage.width) / millimetre, height: Double(cgImage.height) / millimetre)
    }

    /// Crops to a rectangle in pixel coordinates with a top-left origin.
    public func cropped(to pixelRect: CGRect) -> ScanImage? {
        let bounds = CGRect(origin: .zero, size: pixelSize)
        let rect = pixelRect.integral.intersection(bounds)
        guard rect.width >= Self.minimumCropPixels, rect.height >= Self.minimumCropPixels,
              let part = cgImage.cropping(to: rect) else { return nil }
        return ScanImage(cgImage: part, dpi: dpi)
    }

    /// Some devices ignore region offsets and return the glass. Allow 10% or eight pixels of rounding
    /// before treating an oversized image as a full-glass response; never recrop a correctly sized image.
    public func croppingIgnoredRegion(_ area: CGRect) -> ScanImage? {
        let factor = dpi / Units.esclUnitsPerInch
        let expected = CGRect(x: area.minX * factor, y: area.minY * factor,
                              width: area.width * factor, height: area.height * factor)
        let excessWidth = pixelSize.width > expected.width + max(8, expected.width * 0.1)
        let excessHeight = pixelSize.height > expected.height + max(8, expected.height * 0.1)
        guard excessWidth || excessHeight,
              expected.maxX <= pixelSize.width + 8, expected.maxY <= pixelSize.height + 8 else { return nil }
        return cropped(to: expected)
    }

    public func rotatedClockwise() -> ScanImage? {
        let width = cgImage.width, height = cgImage.height
        guard let context = Self.makeContext(width: height, height: width) else { return nil }
        context.translateBy(x: 0, y: CGFloat(width))
        context.rotate(by: -.pi / 2)
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let rotated = context.makeImage() else { return nil }
        return ScanImage(cgImage: rotated, dpi: dpi)
    }

    /// Mirrors left to right.
    public func flippedHorizontally() -> ScanImage? {
        let width = cgImage.width, height = cgImage.height
        guard let context = Self.makeContext(width: width, height: height) else { return nil }
        context.translateBy(x: CGFloat(width), y: 0)
        context.scaleBy(x: -1, y: 1)
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let flipped = context.makeImage() else { return nil }
        return ScanImage(cgImage: flipped, dpi: dpi)
    }

    /// Resamples to `factor` of the pixel size; the physical size stays the same because dpi scales too.
    public func scaled(by factor: Double) -> ScanImage? {
        let width = max(1, Int(saturating: Double(cgImage.width) * factor))
        let height = max(1, Int(saturating: Double(cgImage.height) * factor))
        guard let context = Self.makeContext(width: width, height: height) else { return nil }
        context.interpolationQuality = .high
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        guard let scaled = context.makeImage() else { return nil }
        return ScanImage(cgImage: scaled, dpi: dpi * Double(width) / Double(cgImage.width))
    }

    /// Baseline JPEG data; Quartz embeds JPEG-backed images in PDFs without re-encoding.
    public func jpegData(quality: Double = 0.9) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: quality,
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi
        ]
        // JPEG has no alpha: transparent corners are flattened onto paper white, as they print.
        CGImageDestinationAddImage(destination, Self.flattenedOnWhite(cgImage), options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    /// The image drawn into a DeviceGray context over paper white: one channel, no alpha.
    func grayscale() -> ScanImage? {
        let rect = CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height)
        guard let context = CGContext(
            data: nil, width: cgImage.width, height: cgImage.height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        // A gray context starts black; transparent card corners must land on white.
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(rect)
        context.draw(cgImage, in: rect)
        return context.makeImage().map { ScanImage(cgImage: $0, dpi: dpi) }
    }

    /// The image drawn over opaque white (paper). Returns the input unchanged when it has no alpha channel.
    static func flattenedOnWhite(_ image: CGImage) -> CGImage {
        guard image.alphaInfo != .none, image.alphaInfo != .noneSkipFirst, image.alphaInfo != .noneSkipLast else { return image }
        guard let context = makeContext(width: image.width, height: image.height) else { return image }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: image.width, height: image.height))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    static func makeContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            // Alpha is kept: a cut card has transparent rounded corners, and every redraw must preserve them.
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }
}

extension ScanImage {
    /// Makes an image upright from its EXIF orientation (1...8): mirrored variants flip first, then turn clockwise.
    func applyingEXIFOrientation(_ orientation: Int) -> ScanImage {
        let (mirrored, turns): (Bool, Int) = switch orientation {
        case 2: (true, 0)
        case 3: (false, 2)
        case 4: (true, 2)
        case 5: (true, 3)
        case 6: (false, 1)
        case 7: (true, 1)
        case 8: (false, 3)
        default: (false, 0)
        }
        var result = self
        if mirrored { result = result.flippedHorizontally() ?? result }
        for _ in 0..<turns { result = result.rotatedClockwise() ?? result }
        return result
    }
}

public enum ImageLoadError: LocalizedError {
    case unreadable

    public var errorDescription: String? {
        loc("The file could not be read. Try JPG, PNG, TIFF, HEIC or PDF.")
    }
}

/// Imported images and the number of PDF pages omitted by the import limit. `detectionPages` holds the same
/// pages at `CardGeometry.detectionDPI`, rasterized from the source: card detection reads these, because
/// a page scaled down from 300 dpi loses the pale print that detection needs.
public struct ImageLoadResult: Sendable {
    public let images: [ScanImage]
    public let detectionPages: [ScanImage]
    public let skippedPages: Int
}

public enum ImageLoader {
    /// Images above this many pixels are refused before decoding (a 200 MP bitmap is ~800 MB).
    static let maxPixelCount = 200_000_000
    /// Longest edge / pixel budget of a rasterized PDF page.
    static let maxPDFPixelCount = 120_000_000
    static let maxPDFEdge = 20_000.0
    /// File resolutions below this (screenshots at 72/96 dpi) are metadata noise, not a real scan resolution.
    static let minimumTrustedDPI = 100.0
    static let defaultDPI = 300.0

    /// Decodes image or PDF data. `dpi` overrides the resolution stored in the file.
    public static func load(_ data: Data, dpi: Double? = nil) throws -> ScanImage {
        if data.starts(with: Array("%PDF".utf8)) { return try rasterizeFirstPDFPage(data, dpi: dpi ?? defaultDPI) }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw ImageLoadError.unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let width = (properties?[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let height = (properties?[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        // A file whose size is unknown cannot be checked against the limit: refuse it rather than decode it.
        guard width > 0, height > 0, width * height <= Double(maxPixelCount) else { throw ImageLoadError.unreadable }
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { throw ImageLoadError.unreadable }
        let fileDPI = (properties?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue.nonZero.flatMap {
            $0 >= minimumTrustedDPI ? $0 : nil
        }
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        let result = ScanImage(cgImage: image, dpi: dpi ?? fileDPI ?? defaultDPI)
        return result.applyingEXIFOrientation(orientation)
    }

    /// Decodes up to the PDF page limit, or the first frame of an image file.
    public static func loadPages(_ data: Data) throws -> ImageLoadResult {
        guard data.starts(with: Array("%PDF".utf8)) else {
            let image = try load(data)
            return ImageLoadResult(images: [image], detectionPages: [image], skippedPages: 0)
        }
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider),
              document.numberOfPages > 0 else { throw ImageLoadError.unreadable }
        let count = min(document.numberOfPages, InputLimits.maxPDFPages)
        var images: [ScanImage] = [], detectionPages: [ScanImage] = []
        for pageNumber in 1...count {
            guard let page = document.page(at: pageNumber) else { throw ImageLoadError.unreadable }
            images.append(try rasterizePDFPage(page, dpi: defaultDPI))
            detectionPages.append(try rasterizePDFPage(page, dpi: CardGeometry.detectionDPI))
        }
        return ImageLoadResult(images: images, detectionPages: detectionPages, skippedPages: document.numberOfPages - count)
    }

    static func rasterizeFirstPDFPage(_ data: Data, dpi: Double, pageNumber: Int = 1) throws -> ScanImage {
        guard
            let provider = CGDataProvider(data: data as CFData),
            let document = CGPDFDocument(provider),
            let page = document.page(at: pageNumber)
        else { throw ImageLoadError.unreadable }
        return try rasterizePDFPage(page, dpi: dpi)
    }

    private static func rasterizePDFPage(_ page: CGPDFPage, dpi: Double) throws -> ScanImage {
        let box = page.getBoxRect(.cropBox)
        let turned = page.rotationAngle % 180 != 0
        let pageWidth = turned ? box.height : box.width, pageHeight = turned ? box.width : box.height
        guard pageWidth > 0, pageHeight > 0, dpi > 0 else { throw ImageLoadError.unreadable }
        let wanted = dpi / Units.pointsPerInch
        let scale = min(wanted, maxPDFEdge / max(pageWidth, pageHeight), (Double(maxPDFPixelCount) / (pageWidth * pageHeight)).squareRoot())
        let width = max(1, Int((pageWidth * scale).rounded(.up))), height = max(1, Int((pageHeight * scale).rounded(.up)))
        guard let context = ScanImage.makeContext(width: width, height: height) else { throw ImageLoadError.unreadable }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        // Maps the crop box onto the bitmap. An upright page is scaled directly: the drawing transform from
        // `getDrawingTransform` rendered the page at about a quarter of its size. Rotated pages keep it.
        if page.rotationAngle == 0 {
            context.scaleBy(x: CGFloat(width) / box.width, y: CGFloat(height) / box.height)
            context.translateBy(x: -box.minX, y: -box.minY)
        } else {
            let target = CGRect(x: 0, y: 0, width: width, height: height)
            context.concatenate(page.getDrawingTransform(.cropBox, rect: target, rotate: 0, preserveAspectRatio: true))
        }
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw ImageLoadError.unreadable }
        return ScanImage(cgImage: image, dpi: scale < wanted ? Units.pointsPerInch * scale : dpi)
    }
}

private extension Double {
    var nonZero: Double? { self > 0 ? self : nil }
}

extension ScanImage {
    /// Text height and the spacing of the repeated lines, in millimetres, so the mark looks the same at any dpi.
    private static let watermarkTextHeight = 4.0
    private static let watermarkLineSpacing = 14.0

    /// `text` burned into the pixels: repeated diagonal lines in semi-transparent gray, which also survives black and
    /// white. Same size and dpi, so the card keeps its place on the page.
    public func watermarked(_ text: String) -> ScanImage? {
        let width = cgImage.width, height = cgImage.height
        guard let context = Self.makeContext(width: width, height: height) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(cgImage, in: bounds)
        // Only over the card's own pixels: no gray fragments in the transparent rounded corners.
        context.setBlendMode(.sourceAtop)
        let pixelsPerMM = Units.pixelsPerMillimetre(dpi: dpi)
        let font = CTFontCreateWithName("Helvetica-Bold" as CFString, Self.watermarkTextHeight * pixelsPerMM, nil)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text + "     ", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0.35, alpha: 0.35)
        ]))
        let lineWidth = max(CTLineGetTypographicBounds(line, nil, nil, nil), 1)
        // Rotate about the centre, then cover the whole diagonal: the image's diagonal bounds every rotated row.
        let diagonal = hypot(Double(width), Double(height))
        context.translateBy(x: bounds.midX, y: bounds.midY)
        context.rotate(by: .pi / 6)
        context.textMatrix = .identity
        let spacing = Self.watermarkLineSpacing * pixelsPerMM
        for (row, y) in stride(from: -diagonal / 2, through: diagonal / 2, by: spacing).enumerated() {
            // Every other row shifts by half a line, so the text does not form columns.
            var x = -diagonal / 2 - (row.isMultiple(of: 2) ? 0 : lineWidth / 2)
            while x < diagonal / 2 {
                context.textPosition = CGPoint(x: x, y: y)
                CTLineDraw(line, context)
                x += lineWidth
            }
        }
        return context.makeImage().map { ScanImage(cgImage: $0, dpi: dpi) }
    }

    /// `pixelRects` (top-left origin) burned in as opaque black boxes; same size and dpi. The covered pixels are gone,
    /// so text recognition on the result cannot read them.
    public func redacted(_ pixelRects: [CGRect]) -> ScanImage? {
        let width = cgImage.width, height = cgImage.height
        guard let context = Self.makeContext(width: width, height: height) else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        context.draw(cgImage, in: bounds)
        context.setFillColor(CGColor(gray: 0, alpha: 1))
        for rect in pixelRects {
            let box = rect.integral.intersection(bounds)
            guard !box.isEmpty else { continue }
            // CGContext has a bottom-left origin.
            context.fill(CGRect(x: box.minX, y: CGFloat(height) - box.maxY, width: box.width, height: box.height))
        }
        return context.makeImage().map { ScanImage(cgImage: $0, dpi: dpi) }
    }
}
