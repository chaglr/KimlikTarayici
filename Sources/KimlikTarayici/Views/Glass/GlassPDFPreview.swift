import PDFKit
import SwiftUI

/// The system's PDF view (PDFKit) showing the file that would be saved, so what is previewed is what is written. It
/// scrolls through the pages and keeps the sheet's glass behind it.
struct GlassPDFPreview {
    let data: Data?

    @MainActor
    private func configured() -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        // The system's page shadow shows the white page's edge on light glass; it needs the page breaks.
        view.displaysPageBreaks = true
        view.pageShadowsEnabled = true
        view.backgroundColor = .clear
        return view
    }
}

#if canImport(AppKit)
extension GlassPDFPreview: NSViewRepresentable {
    func makeNSView(context: Context) -> PDFView { configured() }

    func updateNSView(_ view: PDFView, context: Context) {
        view.document = data.flatMap(PDFDocument.init(data:))
    }
}
#else
extension GlassPDFPreview: UIViewRepresentable {
    func makeUIView(context: Context) -> PDFView { configured() }

    func updateUIView(_ view: PDFView, context: Context) {
        view.document = data.flatMap(PDFDocument.init(data:))
    }
}
#endif
