import PDFKit
import SwiftUI

/// The system's PDF view (PDFKit) showing the file that would be saved, so what is previewed is what is written. It
/// scrolls through the pages and keeps the sheet's glass behind it.
struct GlassPDFPreview: NSViewRepresentable {
    let data: Data?

    func makeNSView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displaysPageBreaks = false
        view.backgroundColor = .clear
        return view
    }

    func updateNSView(_ view: PDFView, context: Context) {
        view.document = data.flatMap(PDFDocument.init(data:))
    }
}
