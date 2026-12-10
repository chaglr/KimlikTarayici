import BeamScanCore
import SwiftUI

/// The output sheet's choices for the mode in front, as rows of its grouped `Form`. ID Cards, Documents and Photos share
/// the paper, fill and file size rows, so each reads and works the same in all three. Documents and Photos are saved as
/// PDF or as one image file each; the PDF rows show only for PDF.
struct GlassOutputOptions: View {
    @Environment(AppState.self) private var state
    /// One file per card into a folder instead of one PDF for all.
    @Binding var separateFiles: Bool

    var body: some View {
        switch state.scanMode {
        case .photos:
            let photos = Bindable(state.photos)
            formatRow(photos.format)
            // Paper, size and the rest shape only a PDF; image files keep the scan as it is.
            if state.photos.format == .pdf {
                if state.photos.photos.count > 1 { saveAsRow(photos.separateFiles) }
                paperRows
                DisclosureGroup("Options") {
                    fileSizeRow
                    pdfRows
                }
            }
        case .documents:
            let documents = Bindable(state.documents)
            formatRow(documents.format)
            if state.documents.format == .pdf {
                if state.documents.pages.count > 1 { saveAsRow(documents.separateFiles) }
                paperRows
                // Folded away, so the form is as tall as the smaller page preview (rule 11).
                DisclosureGroup("Options") {
                    Toggle("Searchable PDF for documents (OCR)", isOn: Bindable(state.settings).searchablePDF)
                    fileSizeRow
                    pdfRows
                }
            }
        default:
            cardRows
        }
    }

    private func formatRow(_ format: Binding<SaveFormat>) -> some View {
        Picker("File format", selection: format) {
            ForEach(SaveFormat.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private func saveAsRow(_ separate: Binding<Bool>) -> some View {
        Picker("Save as", selection: separate) {
            Text("One PDF").tag(false)
            Text("Separate files").tag(true)
        }
        .pickerStyle(.segmented)
    }

    /// The layout is chosen from the page previews under the form (`GlassLayoutChoices`).
    @ViewBuilder
    private var cardRows: some View {
        if state.outputCards.count > 1 { saveAsRow($separateFiles) }
        paperRows
        DisclosureGroup("Options") {
            fileSizeRow
            LabeledContent("Watermark") {
                TextField("Watermark", text: Bindable(state.settings).watermarkText, prompt: Text("Copy only for …")).labelsHidden()
            }
            pdfRows
        }
    }

    /// The paper the PDF's pages are, and whether what is on them is enlarged to fill it.
    @ViewBuilder
    private var paperRows: some View {
        Picker("Paper", selection: Bindable(state.settings).paper) {
            ForEach(Paper.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        Toggle("Fill the page", isOn: Bindable(state.settings).fillsPage)
    }

    private var fileSizeRow: some View {
        Picker("File", selection: Bindable(state.settings).fileSizeLimit) {
            ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
        }
    }

    /// Colour and password for every PDF; the password is used for saving and sharing, never for printing.
    @ViewBuilder
    private var pdfRows: some View {
        Toggle("Black and white", isOn: Bindable(state.settings).blackAndWhite)
        // An iOS Form shows a field's prompt, not its label; LabeledContent shows the label on both platforms.
        LabeledContent("PDF password") {
            SecureField("PDF password", text: Bindable(state.settings).pdfPassword, prompt: Text("Optional")).labelsHidden()
        }
    }
}
