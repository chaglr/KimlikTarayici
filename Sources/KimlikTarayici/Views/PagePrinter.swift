import AppKit
import KimlikCore
import PDFKit

/// View-side helper: prints a finished PDF (every page) at exactly 100 %, so cards come out at their real size.
enum PagePrinter {
    @MainActor
    static func print(_ pdf: Data, jobTitle: String) throws {
        guard let document = PDFDocument(data: pdf), let first = document.page(at: 0) else {
            throw PDFComposerError.cannotCreate
        }
        let paper = first.bounds(for: .mediaBox).size
        let info = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
        info.paperSize = NSSize(width: paper.width, height: paper.height)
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
