import CoreGraphics
import Foundation
import ImageIO

/// A raster image together with its scan resolution, so the physical size survives crops and rotations.
public struct ScanImage: @unchecked Sendable {
    // CGImage is immutable and safe to share across threads.
    public let cgImage: CGImage
    public let dpi: Double

    public init(cgImage: CGImage, dpi: Double) {
        self.cgImage = cgImage
        self.dpi = dpi > 0 ? dpi : 72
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
        guard rect.width >= 4, rect.height >= 4, let part = cgImage.cropping(to: rect) else { return nil }
        return ScanImage(cgImage: part, dpi: dpi)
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

    /// Resamples to `factor` of the pixel size; the physical size stays the same because dpi scales too.
    public func scaled(by factor: Double) -> ScanImage? {
        let width = max(1, Int(Double(cgImage.width) * factor)), height = max(1, Int(Double(cgImage.height) * factor))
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
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        return CGImageDestinationFinalize(destination) ? data as Data : nil
    }

    static func makeContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
    }
}

public enum ImageLoadError: LocalizedError {
    case unreadable

    public var errorDescription: String? {
        loc("Dosya okunamadı. JPG, PNG, TIFF, HEIC veya PDF deneyin.")
    }
}

public enum ImageLoader {
    /// Decodes image or PDF data. `dpi` overrides the resolution stored in the file.
    public static func load(_ data: Data, dpi: Double? = nil) throws -> ScanImage {
        if data.starts(with: Array("%PDF".utf8)) { return try rasterizeFirstPDFPage(data, dpi: dpi ?? 300) }
        guard
            let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { throw ImageLoadError.unreadable }
        let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        let fileDPI = (properties?[kCGImagePropertyDPIWidth] as? NSNumber)?.doubleValue
        let orientation = (properties?[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        var result = ScanImage(cgImage: image, dpi: dpi ?? fileDPI ?? 300)
        // Honour EXIF rotation for phone photos; mirrored variants are rare for documents.
        let turns = [6: 1, 3: 2, 8: 3][orientation] ?? 0
        for _ in 0..<turns { result = result.rotatedClockwise() ?? result }
        return result
    }

    static func rasterizeFirstPDFPage(_ data: Data, dpi: Double) throws -> ScanImage {
        guard
            let provider = CGDataProvider(data: data as CFData),
            let document = CGPDFDocument(provider),
            let page = document.page(at: 1)
        else { throw ImageLoadError.unreadable }
        let box = page.getBoxRect(.mediaBox)
        let scale = dpi / 72
        let width = Int((box.width * scale).rounded(.up)), height = Int((box.height * scale).rounded(.up))
        guard let context = ScanImage.makeContext(width: width, height: height) else { throw ImageLoadError.unreadable }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -box.minX, y: -box.minY)
        context.drawPDFPage(page)
        guard let image = context.makeImage() else { throw ImageLoadError.unreadable }
        return ScanImage(cgImage: image, dpi: dpi)
    }
}
