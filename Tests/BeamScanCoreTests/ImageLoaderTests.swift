import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import BeamScanCore

@Suite("ImageLoader")
struct ImageLoaderTests {
    private func png(width: Int, height: Int, dpi: Double?) throws -> Data {
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        var options: [CFString: Any] = [:]
        if let dpi { options[kCGImagePropertyDPIWidth] = dpi; options[kCGImagePropertyDPIHeight] = dpi }
        let image = try #require(context.makeImage())
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    @Test func lowFileDPIIsTreatedAsMissing() throws {
        #expect(try ImageLoader.load(png(width: 40, height: 30, dpi: 72)).dpi == 300)
        #expect(try ImageLoader.load(png(width: 40, height: 30, dpi: nil)).dpi == 300)
        #expect(abs(try ImageLoader.load(png(width: 40, height: 30, dpi: 600)).dpi - 600) < 0.5)
    }

    @Test func explicitDPIWinsOverFile() throws {
        #expect(try ImageLoader.load(png(width: 40, height: 30, dpi: 72), dpi: 150).dpi == 150)
    }

    @Test func hugeImageIsRejectedBeforeDecoding() throws {
        // 15 000 x 14 000 = 210 MP of flat gray: a few hundred KB as PNG, ~210 MB if decoded.
        let (width, height) = (15_000, 14_000)
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        let image = try #require(context.makeImage())
        let encoded = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(encoded, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        #expect(throws: ImageLoadError.self) { try ImageLoader.load(encoded as Data) }
    }

    @Test func garbageIsUnreadable() {
        #expect(throws: ImageLoadError.self) { try ImageLoader.load(Data("hello".utf8)) }
    }

    private func pdf(mediaBox: CGRect, cropBox: CGRect?, rotate: Int) throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        var box = mediaBox
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        var info: [CFString: Any] = [:]
        if var cropBox {
            info[kCGPDFContextCropBox] = withUnsafeBytes(of: &cropBox) { Data($0) } as CFData
        }
        info[kCGPDFContextCreator] = "test"
        context.beginPDFPage(info as CFDictionary)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(mediaBox)
        context.endPDFPage()
        context.closePDF()
        var bytes = data as Data
        if rotate != 0, let range = bytes.range(of: Data("/Type /Page\n".utf8)) ?? bytes.range(of: Data("/Type /Page".utf8)) {
            bytes.replaceSubrange(range, with: Data("/Type /Page /Rotate \(rotate)".utf8))
        }
        return bytes
    }

    @Test func pdfHonoursCropBox() throws {
        let media = CGRect(x: 0, y: 0, width: 612, height: 792)
        let data = try pdf(mediaBox: media, cropBox: CGRect(x: 100, y: 100, width: 144, height: 72), rotate: 0)
        let image = try ImageLoader.load(data, dpi: 144)
        #expect(image.cgImage.width == 288 && image.cgImage.height == 144)
        #expect(abs(image.dpi - 144) < 0.01)
    }

    @Test func pdfHonoursPageRotation() throws {
        let data = try pdf(mediaBox: CGRect(x: 0, y: 0, width: 200, height: 100), cropBox: nil, rotate: 90)
        let image = try ImageLoader.load(data, dpi: 72)
        #expect(image.cgImage.width == 100 && image.cgImage.height == 200)
    }

    @Test func pdfRasterIsClamped() throws {
        let data = try pdf(mediaBox: CGRect(x: 0, y: 0, width: 612, height: 792), cropBox: nil, rotate: 0)
        let image = try ImageLoader.load(data, dpi: 20_000)
        #expect(image.cgImage.width * image.cgImage.height <= ImageLoader.maxPDFPixelCount + 100_000)
        #expect(max(image.cgImage.width, image.cgImage.height) <= Int(ImageLoader.maxPDFEdge) + 1)
        #expect(image.dpi < 20_000)
    }
}
