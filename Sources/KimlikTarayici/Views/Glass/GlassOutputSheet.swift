import KimlikCore
import SwiftUI

/// Where a scan becomes a file: a preview and the few choices that shape it, then Save (and Print for cards). The same
/// sheet for ID Cards (the A4 page), Photos (the image files) and Documents (the PDF); it opens from the step's Save
/// button, and nothing about the output is on the main screen. The choices are a grouped `Form`.
struct GlassOutputSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private static let previewSize = CGSize(width: 232, height: 328)
    /// Save and Print wait for the sheet to close: a panel cannot open over a closing sheet.
    private static let closeDelay = Duration.milliseconds(250)

    @State private var previewPDF: Data?

    private var mode: ScanMode { state.scanMode }

    /// Changes whenever a choice that shapes the page changes, so the preview is built again.
    private var previewKey: String {
        let settings = state.settings
        return "\(settings.arrangement)|\(settings.sizeMode)|\(settings.overflow)|\(settings.fileSizeLimit)"
    }

    var body: some View {
        VStack(spacing: GlassMetrics.margin) {
            HStack(alignment: .top, spacing: GlassMetrics.margin) {
                preview.frame(width: Self.previewSize.width, height: Self.previewSize.height)
                Form { options }
                    .formStyle(.grouped)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: Self.previewSize.height)
            }
            buttons
        }
        .padding(GlassMetrics.margin)
        .frame(width: 620)
        .foregroundStyle(.secondary)
        .task(id: previewKey) {
            guard mode.usesCards else { return }
            previewPDF = await state.export.previewPDF()
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        switch mode {
        case .photos:
            GlassTileGrid(images: state.photos.photos.prefix(4).map(\.thumbnail), ratio: 1.5)
        case .documents:
            GlassTileGrid(images: state.documents.pages.prefix(4).map { ($0.thumbnail ?? $0.image).cgImage }, ratio: 210 / 297)
        default:
            GlassPDFPreview(data: previewPDF)
                .overlay { if previewPDF == nil { ProgressView() } }
        }
    }

    // MARK: - Options

    @ViewBuilder
    private var options: some View {
        switch mode {
        case .photos:
            Picker("File format", selection: Bindable(state.photos).format) {
                ForEach(PhotoFormat.allCases) { Text(verbatim: $0.title).tag($0) }
            }
        case .documents:
            Toggle("Searchable PDF for documents (OCR)", isOn: Bindable(state.settings).searchablePDF)
        default:
            cardOptions
        }
    }

    @ViewBuilder
    private var cardOptions: some View {
        let options = OutputSettings.PageOptions(
            mode: state.scanMode, sideCount: state.outputCards.reduce(0) { $0 + $1.pageSides.count },
            cardCount: state.outputCards.count, cardLimit: OutputSettings.realSizeCardLimit
        )
        if options.showsLayout {
            Picker("Layout", selection: Bindable(state.settings).arrangement) {
                ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
            }
        }
        Picker("Size", selection: Bindable(state.settings).sizeMode) {
            ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
        }
        if options.showsOverflow {
            Picker("Extra cards", selection: Bindable(state.settings).overflow) {
                ForEach(Overflow.allCases) { Text($0.title).tag($0) }
            }
        }
        Picker("File", selection: Bindable(state.settings).fileSizeLimit) {
            ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
        }
    }

    // MARK: - Buttons

    private var buttons: some View {
        GlassEffectContainer(spacing: GlassMetrics.unit) {
            HStack(spacing: GlassMetrics.unit) {
                Button("Cancel") { dismiss() }
                    .buttonStyle(.glass)
                    .keyboardShortcut(.cancelAction)
                if mode.usesCards {
                    Button("Print") { later { await state.printPage() } }
                        .buttonStyle(.glass)
                        .disabled(!state.canSave)
                }
                Button(mode == .photos ? "Save Photos…" : "Save PDF") { later(save) }
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave)
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    private var canSave: Bool { mode == .photos ? state.photos.canSave : state.canSave }

    private func save() async {
        if mode == .photos { state.photos.requestSave() } else { await state.savePDF() }
    }

    private func later(_ work: @escaping @MainActor () async -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(for: Self.closeDelay)
            await work()
        }
    }
}
