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
        view.displaysPageBreaks = false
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
