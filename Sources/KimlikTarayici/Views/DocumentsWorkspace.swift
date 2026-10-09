import KimlikCore
import SwiftUI

struct DocumentsWorkspace: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 12) {
            Text("Load the paper face up in the feeder, or scan a single page on the glass.")
                .foregroundStyle(.secondary)
            HStack {
                Button("Add pages") { Task { await state.documents.scan() } }
                Button("Scan Glass Page") { Task { await state.documents.scan(from: .platen) } }
                Spacer()
                Button("Save PDF") { Task { await state.documents.savePDF() } }
                    .disabled(!state.documents.canSave)
            }
            .disabled(!state.documents.canEdit)
            if state.documents.pages.isEmpty {
                ContentUnavailableView {
                    Label("No pages yet", systemImage: "doc.on.doc")
                } description: {
                    Text("Load the paper face up in the feeder, or scan a single page on the glass.")
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 180))], spacing: 16) {
                        ForEach(Array(state.documents.pages.enumerated()), id: \.element.id) { index, page in
                            pageTile(page, index: index)
                        }
                    }
                }
            }
            Text(verbatim: state.board.status).font(.callout)
        }
        .padding(18)
        .overlay {
            if state.scanner.isScanning {
                ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress, onCancel: state.scanner.cancel)
            }
        }
        .fileExporter(
            isPresented: Binding(get: { state.documents.exportRequest != nil },
                                 set: { if !$0 { state.documents.exportRequest = nil } }),
            document: state.documents.exportRequest.map { PDFFile(data: $0.data) }, contentType: .pdf,
            defaultFilename: state.documents.exportRequest?.fileName,
            onCompletion: state.documents.finishExport
        )
    }

    private func pageTile(_ page: DocumentPage, index: Int) -> some View {
        VStack(spacing: 8) {
            if let thumbnail = page.thumbnail {
                Image(decorative: thumbnail.cgImage, scale: 1)
                    .resizable().scaledToFit().frame(height: 210)
            }
            Text(loc("Page \(index + 1)"))
            HStack {
                Button { state.documents.move(page.id, by: -1) } label: { Image(systemName: "arrow.left") }
                    .accessibilityLabel("Move Page Earlier")
                    .disabled(index == 0)
                Button { state.documents.move(page.id, by: 1) } label: { Image(systemName: "arrow.right") }
                    .accessibilityLabel("Move Page Later")
                    .disabled(index == state.documents.pages.count - 1)
                Button { Task { await state.documents.rotate(page.id) } } label: { Image(systemName: "rotate.right") }
                    .accessibilityLabel("Rotate")
                Button(role: .destructive) { state.documents.delete(page.id) } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Delete")
            }
            .buttonStyle(.borderless)
            .disabled(!state.documents.canEdit)
        }
        .padding(10)
        .background(.quaternary, in: .rect(cornerRadius: 12))
    }
}
