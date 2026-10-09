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
    @Bindable var state: AppState

    private static let imageTypes: [UTType] = [.jpeg, .png, .tiff, .heic, .pdf]

    func body(content: Content) -> some View {
        content
            .alert(isPresented: present(\.presentedError), error: state.presentedError) { _ in
                Button("Tamam") { state.presentedError = nil }
            } message: { error in
                Text(error.failureReason ?? "")
            }
            .fileExporter(
                isPresented: present(\.exportRequest),
                document: state.exportRequest.map { PDFFile(data: $0.data) },
                contentType: .pdf,
                defaultFilename: state.exportRequest?.fileName
            ) { result in
                if let url = state.finishExport(result) { Finder.reveal([url]) }
            }
            .fileDialogDefaultDirectory(state.exportFolder)
            .fileImporter(
                isPresented: present(\.importRequest),
                allowedContentTypes: state.importRequest == .folder ? [.folder] : Self.imageTypes
            ) { result in
                handleImport(result)
            }
            .fileDialogConfirmationLabel(choosesFolder ? Text("Buraya Kaydet") : nil)
            .fileDialogMessage(choosesFolder ? Text("Her kart bu klasöre ayrı bir A4 PDF olarak kaydedilecek.") : nil)
            .onChange(of: state.printRequest?.id) {
                guard let job = state.printRequest else { return }
                state.printRequest = nil
                do {
                    try PagePrinter.print(job.data, jobTitle: job.title)
                } catch {
                    state.present(error)
                }
            }
    }

    private var choosesFolder: Bool { state.importRequest == .folder }

    private func handleImport(_ result: Result<URL, any Error>) {
        let request = state.pendingImport
        state.importRequest = nil
        switch (request, result) {
        case (.image(let side), .success(let url)):
            Task { await state.importFile(url, for: side) }
        case (.folder, .success(let folder)):
            Task {
                let files = await state.exportSeparatePages(to: folder)
                if !files.isEmpty { Finder.reveal(files) }
            }
        case (.folder, .failure):
            state.folderNotChosen()
        case (_, .failure(let error)):
            state.present(error)
        case (nil, _):
            break
        }
    }

    /// A Bool binding that is true while the optional request is set; closing the panel clears it.
    private func present<T>(_ keyPath: ReferenceWritableKeyPath<AppState, T?>) -> Binding<Bool> {
        Binding(
            get: { state[keyPath: keyPath] != nil },
            set: { if !$0 { state[keyPath: keyPath] = nil } }
        )
    }
}

extension View {
    func filePanels(state: AppState) -> some View {
        modifier(FilePanels(state: state))
    }
}

/// View-side Finder helper.
enum Finder {
    @MainActor
    static func reveal(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
