import KimlikCore
import PDFKit

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// View-side helper: prints a finished PDF (every page) at exactly 100 %, so cards come out at their real size.
enum PagePrinter {
    /// What the print panel ended with: whether the job went out, and layout problems with the chosen paper.
    struct Outcome {
        let sent: Bool
        let warnings: [String]
    }

    private static let pointsPerMillimetre = 72.0 / 25.4
    /// The page layout keeps 10 mm margins; a printer that needs more would clip it.
    private static let layoutMarginMillimetres = 10.0

    #if canImport(AppKit)
    @MainActor
    static func print(_ pdf: Data, jobTitle: String) throws -> Outcome {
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
        let sent = operation.run()
        return Outcome(sent: sent, warnings: sent ? warnings(for: operation.printInfo) : [])
    }

    #else
    /// The system print sheet for the PDF; iOS reports no result back, so a job counts as sent once the sheet opened.
    @MainActor
    static func print(_ pdf: Data, jobTitle: String) throws -> Outcome {
        guard PDFDocument(data: pdf) != nil else { throw PDFComposerError.cannotCreate }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobTitle
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = pdf
        controller.present(animated: true)
        return Outcome(sent: true, warnings: [])
    }
    #endif

    #if canImport(AppKit)
    private static func warnings(for info: NSPrintInfo) -> [String] {
        var notes: [String] = []
        let paper = info.paperSize
        let widthMM = paper.width / pointsPerMillimetre
        let heightMM = paper.height / pointsPerMillimetre
        let isA4 = abs(min(widthMM, heightMM) - 210) < 2 && abs(max(widthMM, heightMM) - 297) < 2
        if !isA4 {
            let size = "\(Int(widthMM.rounded())) × \(Int(heightMM.rounded()))"
            notes.append(loc("The paper is \(size) mm, not A4: the cards may be cut off or misplaced."))
        }
        let area = info.imageablePageBounds
        let margin = max(area.minX, area.minY, paper.width - area.maxX, paper.height - area.maxY) / pointsPerMillimetre
        if margin > layoutMarginMillimetres + 0.5 {
            let edge = Int(margin.rounded())
            notes.append(loc("The printer cannot print within \(edge) mm of the paper edge: parts near the edge may be clipped."))
        }
        return notes
    }
    #endif
}
