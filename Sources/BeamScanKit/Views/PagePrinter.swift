import BeamScanCore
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
    static func print(_ pdf: Data, jobTitle: String) async throws -> Outcome {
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
        return Outcome(sent: sent, warnings: sent ? warnings(for: operation.printInfo, expected: paper) : [])
    }

    #else
    /// The system print sheet for the PDF; returns once it closes, sent only when the job went to a printer.
    @MainActor
    static func print(_ pdf: Data, jobTitle: String) async throws -> Outcome {
        guard PDFDocument(data: pdf) != nil else { throw PDFComposerError.cannotCreate }
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = jobTitle
        let controller = UIPrintInteractionController.shared
        controller.printInfo = info
        controller.printingItem = pdf
        controller.delegate = PrintParent.shared
        let sent = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, any Error>) in
            controller.present(animated: true) { _, completed, error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume(returning: completed) }
            }
        }
        return Outcome(sent: sent, warnings: [])
    }

    /// Hands UIKit a controller that is still on screen; left alone it picks the output sheet that just closed.
    @MainActor
    private final class PrintParent: NSObject, UIPrintInteractionControllerDelegate {
        static let shared = PrintParent()

        func printInteractionControllerParentViewController(
            _ printInteractionController: UIPrintInteractionController
        ) -> UIViewController? {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let window = scenes.first { $0.activationState == .foregroundActive }?.keyWindow ?? scenes.first?.keyWindow
            var controller = window?.rootViewController
            while let presented = controller?.presentedViewController, !presented.isBeingDismissed {
                controller = presented
            }
            return controller
        }
    }
    #endif

    #if canImport(AppKit)
    /// `expected` is the PDF's page size in points: the paper the layout was made for (A4 or Letter).
    private static func warnings(for info: NSPrintInfo, expected: CGSize) -> [String] {
        var notes: [String] = []
        let paper = info.paperSize
        func sides(_ size: CGSize) -> [Double] { [size.width, size.height].map { $0 / pointsPerMillimetre }.sorted() }
        func text(_ size: CGSize) -> String {
            "\(Int((size.width / pointsPerMillimetre).rounded())) × \(Int((size.height / pointsPerMillimetre).rounded()))"
        }
        if zip(sides(paper), sides(expected)).contains(where: { abs($0 - $1) >= 2 }) {
            notes.append(loc("The paper is \(text(paper)) mm, not \(text(expected)) mm: the cards may be cut off or misplaced."))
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
