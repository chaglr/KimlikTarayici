import AppKit
import KimlikCore
import SwiftUI
import UniformTypeIdentifiers

/// The finished PDF as a document for `.fileExporter`.
struct PDFFile: FileDocument {
    static let readableContentTypes: [UTType] = [.pdf]
    let data: Data

    init(data: Data) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// The window's error alert, save panel, open panels and print panel, driven by the requests in `AppState`.
private struct FilePanels: ViewModifier {
    @Environment(AppState.self) private var state

    private static let imageTypes: [UTType] = [.jpeg, .png, .tiff, .heic, .pdf]

    func body(content: Content) -> some View {
        content
            .alert(isPresented: present(state.board, \.presentedError), error: state.board.presentedError) { _ in
                Button("Tamam") { state.board.presentedError = nil }
            } message: { error in
                Text(error.failureReason ?? "")
            }
            .fileExporter(
                isPresented: present(state.export, \.exportRequest),
                document: state.export.exportRequest.map { PDFFile(data: $0.data) },
                contentType: .pdf,
                defaultFilename: state.export.exportRequest?.fileName
            ) { result in
                if let url = state.export.finishExport(result) { Finder.reveal([url]) }
            }
            .fileDialogDefaultDirectory(state.export.exportFolder)
            .fileImporter(
                isPresented: present(state.export, \.importRequest),
                allowedContentTypes: state.export.importRequest == .folder ? [.folder] : Self.imageTypes
            ) { result in
                handleImport(result)
            }
            .fileDialogConfirmationLabel(choosesFolder ? Text("Buraya Kaydet") : nil)
            .fileDialogMessage(choosesFolder ? Text("Her kart bu klasöre ayrı bir A4 PDF olarak kaydedilecek.") : nil)
            .onChange(of: state.export.printRequest?.id) {
                guard let job = state.export.printRequest else { return }
                state.export.printRequest = nil
                do {
                    try PagePrinter.print(job.data, jobTitle: job.title)
                } catch {
                    state.board.present(error)
                }
            }
    }

    private var choosesFolder: Bool { state.export.importRequest == .folder }

    private func handleImport(_ result: Result<URL, any Error>) {
        let request = state.export.pendingImport
        state.export.importRequest = nil
        switch (request, result) {
        case (.image(let side), .success(let url)):
            Task { await state.importFile(url, for: side) }
        case (.folder, .success(let folder)):
            Task {
                let files = await state.batch.exportSeparatePages(to: folder)
                if !files.isEmpty { Finder.reveal(files) }
            }
        case (.folder, .failure):
            state.export.folderNotChosen()
        case (_, .failure(let error)):
            state.board.present(error)
        case (nil, _):
            break
        }
    }

    /// A Bool binding that is true while the optional request is set; closing the panel clears it.
    private func present<Root: AnyObject, T>(_ root: Root, _ keyPath: ReferenceWritableKeyPath<Root, T?>) -> Binding<Bool> {
        Binding(
            get: { root[keyPath: keyPath] != nil },
            set: { if !$0 { root[keyPath: keyPath] = nil } }
        )
    }
}

extension View {
    func filePanels() -> some View {
        modifier(FilePanels())
    }
}

/// View-side Finder helper.
enum Finder {
    @MainActor
    static func reveal(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
