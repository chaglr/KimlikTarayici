import CoreGraphics
import Foundation
@testable import KimlikCore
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
        let pages = try ImageLoader.loadPages(data as Data)
        #expect(pages.count == 2)
        #expect(pages.allSatisfy { $0.cgImage.width == 300 && $0.cgImage.height == 150 })
        let firstBytes = try #require(pages[0].cgImage.dataProvider?.data)
        let secondBytes = try #require(pages[1].cgImage.dataProvider?.data)
        #expect(CFDataGetBytePtr(firstBytes)?[pages[0].cgImage.bytesPerRow * 75 + 150 * 4] == 0)
        #expect(CFDataGetBytePtr(secondBytes)?[pages[1].cgImage.bytesPerRow * 75 + 150 * 4] == 255)
    }

    @Test func rejectsInvalidPageData() {
        #expect(throws: ImageLoadError.self) { try ImageLoader.loadPages(Data("%PDF invalid".utf8)) }
    }
}
