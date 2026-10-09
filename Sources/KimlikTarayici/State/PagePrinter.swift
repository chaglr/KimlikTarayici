import AppKit
import KimlikCore
import PDFKit

/// Prints the composed A4 page at exactly 100 %, so cards come out at their real size.
enum PagePrinter {
    @MainActor
    static func print(_ images: [ScanImage], layout: PageLayout, jobTitle: String) throws {
        // Full quality for paper; the temporary file is removed as soon as the job is spooled.
        let url = FileManager.default.temporaryDirectory.appending(path: "druck-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write(images, layout: layout, to: url)
        guard let document = PDFDocument(url: url) else { throw PDFComposerError.cannotCreate }

        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.paperSize = NSSize(width: layout.page.width / 25.4 * 72, height: layout.page.height / 25.4 * 72)
        info.orientation = .portrait
        (info.topMargin, info.bottomMargin, info.leftMargin, info.rightMargin) = (0, 0, 0, 0)
        info.isHorizontallyCentered = false
        info.isVerticallyCentered = false
        guard let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false)
        else { throw PDFComposerError.cannotCreate }
        operation.jobTitle = jobTitle
        operation.showsPrintPanel = true
        operation.showsProgressPanel = true
        operation.run()
    }
}
