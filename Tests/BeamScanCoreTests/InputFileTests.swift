import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

struct InputFileTests {
    @Test func acceptsSupportedFilesOnly() {
        for suffix in ["png", "JPG", "jpeg", "HEIC", "tif", "TIFF", "pdf"] {
            #expect(InputFileTypes.accepts(URL(fileURLWithPath: "/tmp/scan.\(suffix)")))
        }
        for suffix in ["txt", "gif", "svg", "", "pdf.exe"] {
            #expect(!InputFileTypes.accepts(URL(fileURLWithPath: "/tmp/scan.\(suffix)")))
        }
        #expect(!InputFileTypes.accepts(URL(string: "https://example.com/scan.pdf")!))
    }

    @Test func loadsAllPDFPagesInOrder() throws {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        var box = CGRect(x: 0, y: 0, width: 72, height: 36)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for gray in [0.0, 1.0] {
            context.beginPDFPage(nil)
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(box)
            context.endPDFPage()
        }
        context.closePDF()
        let result = try ImageLoader.loadPages(data as Data)
        let pages = result.images
        #expect(result.skippedPages == 0)
        #expect(pages.count == 2)
        #expect(pages.allSatisfy { $0.cgImage.width == 300 && $0.cgImage.height == 150 })
        let firstBytes = try #require(pages[0].cgImage.dataProvider?.data)
        let secondBytes = try #require(pages[1].cgImage.dataProvider?.data)
        #expect(CFDataGetBytePtr(firstBytes)?[pages[0].cgImage.bytesPerRow * 75 + 150 * 4] == 0)
        #expect(CFDataGetBytePtr(secondBytes)?[pages[1].cgImage.bytesPerRow * 75 + 150 * 4] == 255)
    }

    @Test(arguments: [49, 50, 51, 57])
    func capsPDFPages(pageCount: Int) throws {
        let data = NSMutableData()
        let consumer = try #require(CGDataConsumer(data: data))
        var box = CGRect(x: 0, y: 0, width: 12, height: 12)
        let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
        for _ in 0..<pageCount {
            context.beginPDFPage(nil)
            context.endPDFPage()
        }
        context.closePDF()
        let result = try ImageLoader.loadPages(data as Data)
        #expect(result.images.count == min(pageCount, InputLimits.maxPDFPages))
        #expect(result.skippedPages == max(0, pageCount - InputLimits.maxPDFPages))
    }

    @Test func loadsImageWithoutSkippedPages() throws {
        let context = try #require(ScanImage.makeContext(width: 12, height: 12))
        let image = try #require(context.makeImage())
        let data = try #require(ScanImage(cgImage: image, dpi: 300).jpegData())
        let result = try ImageLoader.loadPages(data)
        #expect(result.images.count == 1)
        #expect(result.skippedPages == 0)
    }

    @Test func rejectsInvalidPageData() {
        #expect(throws: ImageLoadError.self) { try ImageLoader.loadPages(Data("%PDF invalid".utf8)) }
    }
}
