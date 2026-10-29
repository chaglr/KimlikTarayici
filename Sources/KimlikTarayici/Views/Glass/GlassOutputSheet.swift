import KimlikCore
import PDFKit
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
    private static let previewDelay = Duration.milliseconds(300)

    @State private var previewPDF: Data?
    /// The preview shows the first page; the phone says when more follow.
    @State private var previewPageCount = 0
    // The holder's name lives only while the sheet is open: it is never stored.
    @State private var surname = ""
    @State private var givenName = ""
    @State private var documentType = ""
    /// One PDF per card into a folder instead of one page for all; named per card, so the name fields go.
    @State private var separateFiles = false

    private var mode: ScanMode { state.scanMode }

    /// Changes whenever a choice that shapes the page changes, so the preview is built again.
    private var previewKey: String {
        let settings = state.settings
        return "\(settings.arrangement)|\(settings.paper)|\(settings.fileSizeLimit)|\(settings.blackAndWhite)|\(settings.watermark)"
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    /// A phone, or text too large for the side-by-side sheet: everything goes in one scrolling column.
    private var isStacked: Bool {
        #if os(iOS)
        if sizeClass == .compact { return true }
        #endif
        return typeSize.isAccessibilitySize
    }

    private var showsLayout: Bool { mode.usesCards && pageOptions.showsLayout }
    private var showsNames: Bool { mode.usesCards && !separateFiles }

    var body: some View {
        VStack(spacing: GlassMetrics.margin) {
            if isStacked {
                // One Form scrolls the preview, choices and name together; a Form inside a ScrollView has no height.
                Form {
                    Section {
                        previewBox.frame(maxWidth: .infinity)
                            .accessibilityValue(previewPageCount > 1 ? loc("Pages: \(previewPageCount)") : "")
                        if previewPageCount > 1 {
                            // VoiceOver hears the count on the preview itself.
                            Text(loc("Pages: \(previewPageCount)")).font(.footnote).frame(maxWidth: .infinity)
                                .accessibilityHidden(true)
                        }
                    }
                    Section { options }
                    if showsLayout { Section { GlassLayoutChoices() } }
                    if showsNames { Section { nameFields } }
                }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            } else {
                HStack(alignment: .top, spacing: GlassMetrics.margin) {
                    previewBox
                    // The layout previews share the form's column, so the sheet stays as tall as the page preview.
                    VStack(spacing: GlassMetrics.unit) {
                        Form { options }
                            .formStyle(.grouped)
                            .scrollContentBackground(.hidden)
                        if showsLayout { GlassLayoutChoices() }
                    }
                    .frame(height: Self.previewSize.height, alignment: .top)
                }
                if showsNames { nameFields }
            }
            buttons
        }
        .padding(GlassMetrics.margin)
        .frame(width: isStacked ? nil : 620)
        .foregroundStyle(.secondary)
        .onAppear { documentType = CardDeck.documentTypes(of: state.outputCards) }
        .task(id: previewKey) {
            guard mode.usesCards else { return }
            // Typing in the watermark field changes the key per keystroke; a new key cancels this wait.
            try? await Task.sleep(for: Self.previewDelay)
            guard !Task.isCancelled else { return }
            previewPDF = await state.export.previewPDF()
            previewPageCount = previewPDF.flatMap(PDFDocument.init(data:))?.pageCount ?? 0
        }
    }

    // MARK: - Preview

    private var previewBox: some View {
        preview.frame(width: Self.previewSize.width, height: Self.previewSize.height)
    }

    @ViewBuilder
    private var preview: some View {
        switch mode {
        case .photos:
            GlassTileGrid(images: state.photos.photos.prefix(4).map(\.thumbnail), ratio: 1.5) { number, _ in loc("Photo \(number)") }
        case .documents:
            let pages = state.documents.pages.prefix(4).map { ($0.thumbnail ?? $0.image).cgImage }
            GlassTileGrid(images: pages, ratio: 210 / 297) { number, _ in
                loc("Page \(number)")
            }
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
            pdfOptions
        default:
            cardOptions
            pdfOptions
        }
    }

    /// Colour and password for every PDF; the password is used for saving and sharing, never for printing.
    @ViewBuilder
    private var pdfOptions: some View {
        Toggle("Black and white", isOn: Bindable(state.settings).blackAndWhite)
        // An iOS Form shows a field's prompt, not its label; LabeledContent shows the label on both platforms.
        LabeledContent("PDF password") {
            SecureField("PDF password", text: Bindable(state.settings).pdfPassword, prompt: Text("Optional")).labelsHidden()
        }
    }

    private var pageOptions: OutputSettings.PageOptions {
        OutputSettings.PageOptions(mode: state.scanMode, sideCount: state.outputCards.reduce(0) { $0 + $1.pageSides.count })
    }

    /// The layout is chosen from the page previews under the form (`GlassLayoutChoices`).
    @ViewBuilder
    private var cardOptions: some View {
        if state.outputCards.count > 1 {
            Picker("Save as", selection: $separateFiles) {
                Text("One page").tag(false)
                Text("Separate files").tag(true)
            }
            .pickerStyle(.segmented)
        }
        Picker("Paper", selection: Bindable(state.settings).paper) {
            ForEach(Paper.allCases) { Text(verbatim: $0.title).tag($0) }
        }
        Picker("File", selection: Bindable(state.settings).fileSizeLimit) {
            ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
        }
        LabeledContent("Watermark") {
            TextField("Watermark", text: Bindable(state.settings).watermarkText, prompt: Text("Copy only for …")).labelsHidden()
        }
    }

    // MARK: - File name

    /// `Surname_Name_Date_Type`: the parts the user fills in here, with the scan date between them.
    private var nameFields: some View {
        VStack(alignment: .leading, spacing: GlassMetrics.unit) {
            let fields = isStacked ? AnyLayout(VStackLayout(spacing: GlassMetrics.unit))
                : AnyLayout(HStackLayout(spacing: GlassMetrics.unit))
            fields {
                TextField("Surname", text: $surname)
                TextField("Given name", text: $givenName)
                TextField("Document type", text: $documentType)
            }
            .textFieldStyle(.roundedBorder)
            Text(verbatim: fileName + ".pdf")
                .font(.caption)
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private var fileName: String {
        FileNaming.personal(surname: surname, givenName: givenName,
                            date: state.outputCards.map(\.scanDate).min() ?? .now, documentType: documentType)
    }

    // MARK: - Buttons

    /// One row while the titles fit; stacked full width when a language makes them wrap (German on an iPhone).
    private var buttons: some View {
        GlassEffectContainer(spacing: GlassMetrics.unit) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: GlassMetrics.unit) { buttonItems }.fixedSize()
                VStack(spacing: GlassMetrics.unit) { buttonItems }.buttonSizing(.flexible)
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private var buttonItems: some View {
        Button("Cancel") { dismiss() }
            .buttonStyle(.glass)
            .keyboardShortcut(.cancelAction)
        if mode.usesCards {
            Button("Print") { later { await state.printPage() } }
                .buttonStyle(.glass)
                .disabled(!state.canSave || separateFiles)
        }
        Button(saveTitle) {
            if separateFiles {
                later { state.export.requestFolderExport() }
                return
            }
            // Read before the sheet closes: its fields go with it.
            let name = mode.usesCards ? fileName : nil
            if mode.usesCards { state.intelligence.learn(savedType: documentType, for: state.outputCards) }
            later { await save(fileName: name) }
        }
            .glassStyle(prominent: true)
            .keyboardShortcut(.defaultAction)
            .disabled(!canSave)
    }

    private var saveTitle: LocalizedStringKey {
        mode == .photos ? "Save Photos…" : separateFiles ? "Save to Folder…" : "Save PDF"
    }

    private var canSave: Bool { mode == .photos ? state.photos.canSave : state.canSave }

    private func save(fileName: String?) async {
        if mode == .photos { state.photos.requestSave() } else { await state.savePDF(fileName: fileName) }
    }

    private func later(_ work: @escaping @MainActor () async -> Void) {
        dismiss()
        Task {
            try? await Task.sleep(for: Self.closeDelay)
            await work()
        }
    }
}

extension View {
    /// Lets the Mac's Save and Print commands open the output sheet; iOS has no menu bar.
    func outputSheetCommand(canSave: Bool, canPrint: Bool, open: @escaping @MainActor () -> Void) -> some View {
        #if os(macOS)
        focusedSceneValue(\.outputSheet, OutputSheetCommand(canSave: canSave, canPrint: canPrint, open: open))
        #else
        self
        #endif
    }
}

/// The page layouts side by side, each drawn with the cards where they would land on its first page; a click picks
/// that layout.
private struct GlassLayoutChoices: View {
    @Environment(AppState.self) private var state

    private let pageHeight: CGFloat = 120
    /// An A4 page's width at `pageHeight`; a wider paper (US Letter) is scaled to it, so three fit an iPhone row.
    private let pageWidth: CGFloat = 85

    var body: some View {
        HStack(alignment: .top, spacing: GlassMetrics.unit * 2) {
            ForEach(Arrangement.allCases) { arrangement in
                choice(arrangement, pages: state.export.previewPages(for: state.outputCards, arrangement: arrangement))
            }
        }
    }

    private func choice(_ arrangement: Arrangement, pages: [(layout: PageLayout, sides: [SideImage])]) -> some View {
        let isSelected = state.settings.arrangement == arrangement
        return Button {
            state.settings.arrangement = arrangement
        } label: {
            VStack(spacing: GlassMetrics.unit) {
                page(pages.first)
                    .padding(GlassMetrics.unit / 2)
                    .overlay {
                        RoundedRectangle(cornerRadius: GlassMetrics.unit / 2)
                            .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), lineWidth: 2)
                    }
                Text(arrangement.title)
                    .font(.caption)
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                if pages.count > 1 {
                    Text(loc("Pages: \(pages.count)")).font(.caption2)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The first page in miniature: white paper with each side's thumbnail at its frame.
    private func page(_ page: (layout: PageLayout, sides: [SideImage])?) -> some View {
        let paper = page?.layout.page ?? state.settings.paper.size
        let scale = min(pageHeight / paper.height, pageWidth / paper.width)
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(.white)
            if let page {
                ForEach(Array(zip(page.layout.frames, page.sides).enumerated()), id: \.offset) { _, item in
                    Image(decorative: item.1.thumbnail, scale: 1)
                        .resizable()
                        .frame(width: item.0.width * scale, height: item.0.height * scale)
                        .offset(x: item.0.minX * scale, y: item.0.minY * scale)
                }
            }
        }
        .frame(width: paper.width * scale, height: paper.height * scale, alignment: .topLeading)
        // Matches the page preview, which the PDF draws in grey.
        .grayscale(state.settings.blackAndWhite ? 1 : 0)
        .frame(height: pageHeight, alignment: .bottom)
        .shadow(color: .black.opacity(0.25), radius: 1)
    }
}
