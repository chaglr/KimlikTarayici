import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import BeamScanCore

struct PDFMergeTests {
    /// One page per width, so page order shows in the media boxes.
    private func pdf(widths: [CGFloat], password: String = "") throws -> Data {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        let info: CFDictionary? = password.isEmpty ? nil : [
            kCGPDFContextUserPassword: password, kCGPDFContextOwnerPassword: password
        ] as CFDictionary
        let context = try #require(CGContext(consumer: consumer, mediaBox: nil, info))
        for width in widths {
            var box = CGRect(x: 0, y: 0, width: width, height: 500)
            context.beginPage(mediaBox: &box)
            context.fill(box.insetBy(dx: 10, dy: 10))
            context.endPage()
        }
        context.closePDF()
        return data as Data
    }

    @Test func existingPagesComeFirst() throws {
        let merged = try PDFMerge.combined(pdf(widths: [100, 200]), then: pdf(widths: [300, 400, 500]))
        let document = try #require(PDFDocument(data: merged))
        let widths = (0..<document.pageCount).compactMap { document.page(at: $0)?.bounds(for: .mediaBox).width }
        #expect(widths == [100, 200, 300, 400, 500])
    }

    @Test func passwordEncryptsResult() throws {
        let merged = try PDFMerge.combined(pdf(widths: [100]), then: pdf(widths: [200]), password: "secret")
        let document = try #require(PDFDocument(data: merged))
        #expect(document.isLocked)
        #expect(document.unlock(withPassword: "secret"))
        #expect(document.pageCount == 2)
    }

    @Test func appendedPagesOpenWithThePassword() throws {
        let merged = try PDFMerge.combined(pdf(widths: [100]), then: pdf(widths: [200], password: "secret"), password: "secret")
        let document = try #require(PDFDocument(data: merged))
        #expect(document.unlock(withPassword: "secret"))
        #expect(document.pageCount == 2)
    }

    @Test func lockedSourceIsRefused() throws {
        #expect(throws: PDFMergeError.locked) {
            try PDFMerge.combined(pdf(widths: [100], password: "secret"), then: pdf(widths: [200]))
        }
        #expect(throws: PDFMergeError.unreadable) {
            try PDFMerge.combined(Data("not a pdf".utf8), then: pdf(widths: [200]))
        }
    }
}
