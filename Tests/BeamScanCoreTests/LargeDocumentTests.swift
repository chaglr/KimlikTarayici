import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

/// Documents larger than an ID-1 card (a passport data page, ID-3: 125 × 88 mm) must keep their own size.
@Suite("Large documents", .serialized)
struct LargeDocumentTests {
    /// Whole A4 glass at `dpi`, white lid, with a 125 × 88 mm passport page of tint `paper` holding separate blocks of
    /// print: photo, text lines and the MRZ band. Each block is smaller than an ID-1 card; together they span ID-3.
    /// shortcut: an untinted (pure white) page is still cut to ID-1, since blobs only join up to ID-1 size.
    private static func passportPage(dpi: Double, paper: Double) -> ScanImage {
        let millimetre = dpi / 25.4
        let width = Int(210 * millimetre), height = Int(297 * millimetre)
        let context = ScanImage.makeContext(width: width, height: height)!
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(gray: paper, alpha: 1)
        context.fill(CGRect(x: 30 * millimetre, y: Double(height) - 118 * millimetre, width: 125 * millimetre, height: 88 * millimetre))
        context.setFillColor(gray: 0.15, alpha: 1)
        // Page origin 30 mm from the left and top; blocks in page millimetres (top-left origin).
        let blocks = [
            CGRect(x: 6, y: 8, width: 35, height: 45),  // photo
            CGRect(x: 50, y: 10, width: 70, height: 4), CGRect(x: 50, y: 20, width: 60, height: 4),
            CGRect(x: 50, y: 30, width: 65, height: 4), CGRect(x: 50, y: 40, width: 55, height: 4),
            CGRect(x: 5, y: 66, width: 115, height: 16)  // MRZ
        ]
        for block in blocks {
            let rect = CGRect(
                x: (30 + block.minX) * millimetre, y: Double(height) - (30 + block.maxY) * millimetre,
                width: block.width * millimetre, height: block.height * millimetre
            )
            context.fill(rect)
        }
        return ScanImage(cgImage: context.makeImage()!, dpi: dpi)
    }

    /// A tinted page (the guilloche background) is one pale blob; darker thresholds leave only its print.
    @Test func tintedPageKeepsThePassportSize() throws {
        let preview = Self.passportPage(dpi: 75, paper: 0.9)
        let rect = try #require(AutoCrop.analyse(preview).cardRect)
        #expect(rect.width / (75 / 25.4) >= 125)
        let card = Deskew.extractCard(from: Self.passportPage(dpi: 150, paper: 0.9), fixUpsideDown: false)
        let size = try #require(card.cardSize)
        #expect(abs(max(size.width, size.height) - 125) < 2)
        #expect(abs(min(size.width, size.height) - 88) < 2)
        // The corners it found cut the same page out again, as the crop by hand starts.
        let corners = try #require(card.corners)
        let again = try #require(Deskew.cutOut(Self.passportPage(dpi: 150, paper: 0.9), corners: corners)).sizeInMillimeters
        #expect(abs(max(again.width, again.height) - 125) < 2)
        #expect(abs(min(again.width, again.height) - 88) < 2)
    }

    @Test func cutOutTakesFourCornersOnly() {
        let page = Self.passportPage(dpi: 75, paper: 0.9)
        #expect(Deskew.cutOut(page, corners: [.zero, CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10)]) == nil)
    }

}
