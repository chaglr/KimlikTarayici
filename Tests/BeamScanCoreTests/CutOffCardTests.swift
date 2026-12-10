import CoreGraphics
import Testing
@testable import BeamScanCore

/// A card against the edge of the glass is cut off on that side and measured short.
struct CutOffCardTests {
    let millimetre = 300.0 / 25.4

    /// 1.6 mm of a dark blue card's left side lies outside the scan.
    func cutOffScan() throws -> ScanImage {
        let width = Int(95 * millimetre), height = Int(70 * millimetre)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 0.99, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.2, green: 0.2, blue: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 8 * millimetre, width: 84 * millimetre, height: 53.98 * millimetre))
        return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    }

    /// Growing it to ID-1 about its centre took a strip of lid in on the other side: by default it keeps its size.
    @Test func cardCutOffByTheScanEdgeKeepsItsMeasuredSize() throws {
        let card = Deskew.extractCard(from: try cutOffScan(), fixUpsideDown: false)
        let size = try #require(card.cardSize)
        #expect(abs(size.width - 84) < 0.5)
        #expect(!card.completedEdge)
    }

    /// Completed: full ID-1 size, the real right edge where it was, the missing strip in the card's own colour.
    @Test func cardCutOffByTheScanEdgeIsCompletedToID1() throws {
        let card = Deskew.extractCard(from: try cutOffScan(), fixUpsideDown: false, completesCutEdges: true)
        let size = try #require(card.cardSize)
        #expect(abs(size.width - 85.6) < 0.05 && abs(size.height - 53.98) < 0.05)
        #expect(card.completedEdge)

        let image = card.image.cgImage
        let margin = ScanTuning.cardMarginMillimetres * millimetre
        let pixels = try rgba(image)
        func pixel(_ x: Double) -> [UInt8] {
            let index = (image.height / 2 * image.width + Int(x)) * 4
            return Array(pixels[index..<index + 4])
        }
        let blue: ([UInt8]) -> Bool = { $0[3] == 255 && $0[2] > 100 && $0[0] < 80 }
        #expect(blue(pixel(margin + 0.5 * millimetre)), "filled strip on the left")
        #expect(blue(pixel(Double(image.width) - margin - 0.5 * millimetre)), "real right edge")
        #expect(pixel(Double(image.width) - margin / 2)[3] == 0, "lid right of the card is cleared")
    }

    /// The lid's pale shadow along one side is left out of the outline, so the card is not measured 4 mm too wide.
    @Test func paleShadowIsNotPartOfTheCard() throws {
        let width = Int(100 * millimetre), height = Int(70 * millimetre)
        let context = try #require(ScanImage.makeContext(width: width, height: height))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: 0.92, alpha: 1)
        context.fill(CGRect(x: 3 * millimetre, y: 8 * millimetre, width: 4 * millimetre, height: 53.98 * millimetre))
        context.setFillColor(red: 0.9, green: 0.3, blue: 0.1, alpha: 1)
        context.fill(CGRect(x: 7 * millimetre, y: 8 * millimetre, width: 85.6 * millimetre, height: 53.98 * millimetre))
        let scan = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        let size = try #require(Deskew.tightestInkQuad(in: scan, millimetre: millimetre)?.sizeInMillimetres(millimetre))
        #expect(abs(size.width - 85.6) < 0.5 && abs(size.height - 53.98) < 0.5)
    }

    /// An outline made taller by the line of shadow under the card shrinks from the bottom; its top edge stays.
    @Test func tallOutlineKeepsItsTopEdge() throws {
        let top = 500.0, height = 54.6 * millimetre, width = 85.6 * millimetre
        let quad = Deskew.Quad(
            topLeft: CGPoint(x: 100, y: top), topRight: CGPoint(x: 100 + width, y: top),
            bottomLeft: CGPoint(x: 100, y: top - height), bottomRight: CGPoint(x: 100 + width, y: top - height)
        )
        let fitted = try #require(quad.fittedToID1(millimetre: millimetre))
        #expect(abs(fitted.bounds.maxY - top) < 0.5)
        #expect(abs(fitted.bounds.height - 53.98 * millimetre) < 0.5)
    }

    private func rgba(_ image: CGImage) throws -> [UInt8] {
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let context = try #require(CGContext(
            data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }
}
