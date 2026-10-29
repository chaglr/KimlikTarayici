#if os(macOS)
import KimlikCore
import SwiftUI
import UniformTypeIdentifiers

struct DocumentsWorkspace: View {
    @Environment(AppState.self) private var state

    @FocusState private var hasFocus: Bool
    @State private var picksExistingPDF = false
    @Environment(\.undoManager) private var undoManager

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Documents").font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text("Load the paper face up in the feeder, or scan a single page on the glass.")
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 4)
            ZStack {
                if state.documents.pages.isEmpty {
                    EmptyPagePreview(hint: loc("No pages yet"))
                        .padding(14)
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))], spacing: 14) {
                            ForEach(Array(state.documents.pages.enumerated()), id: \.element.id) { index, page in
                                pageTile(page, index: index)
                            }
                        }
                        .padding(14)
                    }
                }
                if state.scanner.isScanning {
                    ScanProgressOverlay(
                        phase: state.scanner.phase, progress: state.scanner.progress, onCancel: state.scanner.cancel
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface, in: .rect(cornerRadius: 16))
            .clipShape(.rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                state.scanner.isScanning ? Theme.accent : Theme.separator, lineWidth: 1
            ))
            if let warning = state.board.warning {
                WarningBanner(text: warning) { state.board.warning = nil }
            }
            HStack(spacing: 8) {
                Button("Scan Glass Page") { Task { await state.documents.scan(from: .platen) } }
                    .buttonStyle(.glass)
                Button("Save PDF") { Task { await state.documents.savePDF() } }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.primaryGlass)
                    .disabled(!state.documents.canSave)
                Button("Add to Existing PDF…") { picksExistingPDF = true }
                    .buttonStyle(.glass)
                    .disabled(!state.documents.canSave)
                Spacer(minLength: 8)
            }
            .disabled(!state.documents.canEdit)
            StatusLine(text: state.board.status)
        }
        .padding(14)
        .focusable()
        .focused($hasFocus)
        .onDeleteCommand { state.deleteSelection(undoManager: undoManager) }
        .onKeyPress(.deleteForward) {
            guard state.canDeleteSelection else { return .ignored }
            state.deleteSelection(undoManager: undoManager)
            return .handled
        }
        .fileExporter(
            isPresented: Binding(get: { state.documents.exportRequest != nil },
                                 set: { if !$0 { state.documents.exportRequest = nil } }),
            document: state.documents.exportRequest.map { PDFFile(data: $0.data) }, contentType: .pdf,
            defaultFilename: state.documents.exportRequest?.fileName,
            onCompletion: state.documents.finishExport
        )
        .fileDialogDefaultDirectory(state.documents.exportFolder)
        .fileImporter(isPresented: $picksExistingPDF, allowedContentTypes: [.pdf]) { result in
            switch result {
            case .success(let url): Task { await state.documents.addToExistingPDF(url) }
            case .failure(let error): state.board.present(error)
            }
        }
    }

    private func pageTile(_ page: DocumentPage, index: Int) -> some View {
        VStack(spacing: 8) {
            if let thumbnail = page.thumbnail {
                Image(decorative: thumbnail.cgImage, scale: 1)
                    .resizable().scaledToFit().frame(maxWidth: .infinity, minHeight: 140, maxHeight: 210)
            }
            Text(loc("Page \(index + 1)"))
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
            HStack {
                Button { state.documents.move(page.id, by: -1) } label: { Image(systemName: "arrow.left") }
                    .accessibilityLabel("Move Page Earlier")
                    .disabled(index == 0)
                Button { state.documents.move(page.id, by: 1) } label: { Image(systemName: "arrow.right") }
                    .accessibilityLabel("Move Page Later")
                    .disabled(index == state.documents.pages.count - 1)
                Button { Task { await state.documents.rotate(page.id) } } label: { Image(systemName: "rotate.right") }
                    .accessibilityLabel("Rotate")
                Button(role: .destructive) {
                    state.documents.selectedID = page.id
                    state.deleteSelection(undoManager: undoManager)
                } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Delete")
            }
            .buttonStyle(.borderless)
            .disabled(!state.documents.canEdit)
        }
        .contentShape(.rect)
        .onTapGesture {
            state.documents.selectedID = page.id
            hasFocus = true
        }
        .accessibilityAddTraits(state.documents.selectedID == page.id ? .isSelected : [])
        .padding(8)
        .background(Theme.background, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(
            state.documents.selectedID == page.id ? Theme.accent : Theme.separator,
            lineWidth: state.documents.selectedID == page.id ? 2 : 1
        ))
    }
}
#endif
