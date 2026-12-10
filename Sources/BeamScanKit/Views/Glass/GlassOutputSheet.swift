import BeamScanCore
import PDFKit
import SwiftUI

/// Where a scan becomes a file: a preview and the few choices that shape it, then Save (and Print for cards). The same
/// sheet for ID Cards (the A4 page), Photos (the image files) and Documents (the PDF); it opens from the step's Save
/// button, and nothing about the output is on the main screen. The choices are a grouped `Form`.
struct GlassOutputSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    /// An A4 page that, with the layouts and the name under it, keeps the sheet inside a 620 pt window.
    private static let previewSize = CGSize(width: 164, height: 232)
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
    /// One PDF per card into a folder instead of one PDF for all; named per card, so the name fields go.
    @State private var separateFiles = false

    private var mode: ScanMode { state.scanMode }

    /// Changes whenever a choice that shapes the page changes, so the preview is built again.
    private var previewKey: String {
        let settings = state.settings
        return "\(settings.arrangement)|\(settings.paper)|\(settings.fillsPage)|\(settings.fileSizeLimit)|"
            + "\(settings.blackAndWhite)|\(settings.watermark)"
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
                            Text(loc("Pages: \(previewPageCount)")).font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity)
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
                    // The form gets the page preview's full height, so every row shows without scrolling.
                    Form { options }
                        .formStyle(.grouped)
                        .scrollContentBackground(.hidden)
                        .frame(height: Self.previewSize.height, alignment: .top)
                        // The grouped form sets its sections in by its own inset: taken back, they meet the sheet's
                        // margin and the preview's top, as the rows under them do.
                        .padding([.horizontal, .top], -GlassMetrics.formInset)
                }
                if showsLayout { GlassLayoutChoices() }
                if showsNames { nameFields }
            }
            if !isStacked { buttons }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if isStacked { buttons.padding(GlassMetrics.margin) }
        }
        .padding(isStacked ? 0 : GlassMetrics.margin)
        .frame(width: isStacked ? nil : 620)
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
        // On the phone photos and pages get the row's full width; the page-shaped box left them in one tiny column.
        preview.frame(width: isStacked && !mode.usesCards ? nil : Self.previewSize.width, height: Self.previewSize.height)
    }

    @ViewBuilder
    private var preview: some View {
        switch mode {
        case .photos:
            GlassTileGrid(images: state.photos.photos.prefix(4).map(\.thumbnail), ratio: 1.5, smallestTile: 0) { number, _ in
                loc("Photo \(number)")
            }
        case .documents:
            let pages = state.documents.pages.prefix(4).map { ($0.thumbnail ?? $0.image).cgImage }
            GlassTileGrid(images: pages, ratio: GlassMetrics.pageRatio, smallestTile: 0) { number, _ in
                loc("Page \(number)")
            }
        default:
            GlassPDFPreview(data: previewPDF)
                .overlay { if previewPDF == nil { ProgressView() } }
        }
    }

    // MARK: - Options

    private var options: some View { GlassOutputOptions(separateFiles: $separateFiles) }

    private var pageOptions: OutputSettings.PageOptions {
        OutputSettings.PageOptions(mode: state.scanMode, sideCount: state.outputCards.reduce(0) { $0 + $1.pageSides.count })
    }

    // MARK: - File name

    /// `Surname_Name_Date_Type`: the parts the user fills in here, with the scan date between them, under one header
    /// that shows the name they make.
    private var nameFields: some View {
        VStack(alignment: .leading, spacing: GlassMetrics.unit) {
            HStack(alignment: .firstTextBaseline) {
                Text("File Name").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: GlassMetrics.unit)
                Text(verbatim: fileName + ".pdf")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            let fields = isStacked ? AnyLayout(VStackLayout(spacing: GlassMetrics.unit))
                : AnyLayout(HStackLayout(spacing: GlassMetrics.unit))
            fields {
                TextField("Surname", text: $surname)
                TextField("Given name", text: $givenName)
                TextField("Document type", text: $documentType)
            }
            .textFieldStyle(.roundedBorder)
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
            Group {
                if isStacked {
                    GlassSheetButtonLayout(spacing: GlassMetrics.unit) { buttonItems }
                        .buttonSizing(.flexible)
                } else {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: GlassMetrics.unit) { buttonItems }.fixedSize()
                        VStack(spacing: GlassMetrics.unit) { buttonItems }.buttonSizing(.flexible)
                    }
                }
            }
            .controlSize(.large)
        }
        .frame(maxWidth: .infinity, alignment: isStacked ? .center : .trailing)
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
        switch mode {
        case .photos:
            let photos = state.photos
            return photos.format != .pdf ? "Save Photos…" : photos.separateFiles && photos.photos.count > 1 ? "Save to Folder…" : "Save PDF"
        case .documents: return state.documents.savesToFolder ? "Save to Folder…" : "Save PDF"
        default: return separateFiles ? "Save to Folder…" : "Save PDF"
        }
    }

    private var canSave: Bool { mode == .photos ? state.photos.canSave : state.canSave }

    private func save(fileName: String?) async {
        if mode == .photos {
            state.photos.requestSave()
        } else if mode == .documents, state.documents.savesToFolder {
            state.export.importRequest = .documentsFolder
        } else {
            await state.savePDF(fileName: fileName)
        }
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
/// that layout. Each is a plain system glass button; the chosen one has its title in the accent with a checkmark, so
/// Save stays the one prominent thing in the sheet.
private struct GlassLayoutChoices: View {
    @Environment(AppState.self) private var state

    private let pageHeight: CGFloat = 80
    /// An A4 page's width at `pageHeight`; a wider paper (US Letter) is scaled to it, so three fit an iPhone row.
    private let pageWidth: CGFloat = 57

    var body: some View {
        GlassEffectContainer(spacing: GlassMetrics.unit * 2) {
            HStack(alignment: .top, spacing: GlassMetrics.unit * 2) {
                ForEach(Arrangement.allCases) { arrangement in
                    choice(arrangement, pages: state.export.previewPages(for: state.outputCards, arrangement: arrangement))
                }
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
                // Two lines kept for every title, so the three tiles are one height, and a one-line title centred in
                // them, so the tile's content stays centred. The preview shows the page count.
                let title = Label {
                    Text(arrangement.title)
                } icon: {
                    if isSelected { Image(systemName: "checkmark") }
                }
                .labelStyle(.titleAndIcon)
                .font(.caption)
                .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                .multilineTextAlignment(.center)
                title.lineLimit(2, reservesSpace: true).hidden()
                    .overlay { title.lineLimit(2) }
            }
            .padding(.vertical, GlassMetrics.unit)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.roundedRectangle(radius: GlassMetrics.tileRadius))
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
    }
}
