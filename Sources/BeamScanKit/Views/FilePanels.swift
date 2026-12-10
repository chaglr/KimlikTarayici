import BeamScanCore
import SwiftUI
import UniformTypeIdentifiers

#if canImport(AppKit)
import AppKit
#endif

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
                Button("OK") { state.board.presentedError = nil }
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
            .fileExporter(
                isPresented: present(state.documents, \.exportRequest),
                document: state.documents.exportRequest.map { PDFFile(data: $0.data) },
                contentType: .pdf,
                defaultFilename: state.documents.exportRequest?.fileName,
                onCompletion: state.documents.finishExport
            )
            .fileDialogDefaultDirectory(state.documents.exportFolder ?? state.export.exportFolder)
            .fileImporter(isPresented: isRequest(.existingPDF), allowedContentTypes: [.pdf]) { handleExistingPDF($0) }
            .fileImporter(
                isPresented: isRequest(.folder, .photosFolder, .documentsFolder, .saveAgainFolder),
                allowedContentTypes: [.folder]
            ) { result in
                handleFolderImport(result)
            }
            .fileImporter(
                isPresented: isRequest(.files),
                allowedContentTypes: Self.imageTypes,
                allowsMultipleSelection: true
            ) { result in
                handleFileImport(result)
            }
            .fileDialogConfirmationLabel(choosesFolder ? Text("Save Here") : nil)
            .fileDialogMessage(folderMessage)
            .onChange(of: state.export.printRequest?.id) {
                guard let job = state.export.printRequest else { return }
                state.export.printRequest = nil
                Task {
                    do {
                        let outcome = try await PagePrinter.print(job.data, jobTitle: job.title)
                        state.export.printFinished(sent: outcome.sent, warnings: outcome.warnings)
                    } catch {
                        state.board.present(error)
                    }
                }
            }
    }

    private var choosesFolder: Bool {
        [.folder, .photosFolder, .documentsFolder, .saveAgainFolder].contains(state.export.importRequest)
    }

    private var folderMessage: Text? {
        switch state.export.importRequest {
        case .folder: Text("Each card will be saved to this folder as its own PDF.")
        case .photosFolder:
            if state.photos.format == .pdf && !(state.photos.separateFiles && state.photos.photos.count > 1) {
                Text("The photos will be saved to this folder as one PDF.")
            } else {
                Text("Each photo will be saved to this folder as its own file.")
            }
        case .documentsFolder: Text("Each page will be saved to this folder as its own file.")
        case .saveAgainFolder: Text("Choose the folder once; Save PDF then saves straight into it.")
        case .files, .existingPDF, nil: nil
        }
    }

    private func handleFileImport(_ result: Result<[URL], any Error>) {
        state.export.importRequest = nil
        switch result {
        case .success(let urls): state.startImport(urls)
        case .failure(let error): state.board.present(error)
        }
    }

    private func handleExistingPDF(_ result: Result<URL, any Error>) {
        state.export.importRequest = nil
        switch result {
        case .success(let url): Task { await state.documents.addToExistingPDF(url) }
        case .failure(let error): state.board.present(error)
        }
    }

    private func handleFolderImport(_ result: Result<URL, any Error>) {
        let request = state.export.pendingImport
        state.export.importRequest = nil
        switch (request, result) {
        case (.saveAgainFolder, _):
            if let file = state.export.finishSaveAgain(in: try? result.get()) { Finder.reveal([file]) }
        case (.some(let request), .success(let folder)):
            Task {
                let files = await save(request, into: folder)
                if !files.isEmpty { Finder.reveal(files) }
            }
        case (.folder, .failure):
            state.export.folderNotChosen()
        case (.photosFolder, .failure):
            state.photos.folderNotChosen()
        case (.documentsFolder, .failure):
            state.documents.folderNotChosen()
        case (_, .failure(let error)):
            state.board.present(error)
        default:
            break
        }
    }

    /// Writes what `request` asked a folder for into `folder`; returns the files.
    private func save(_ request: ImportRequest, into folder: URL) async -> [URL] {
        switch request {
        case .folder:
            // A batch saved as separate pages writes its cards; the glass output sheet writes the cards on the page.
            state.scanMode == .multi && state.batch.session.layout == .separatePages
                ? await state.batch.exportSeparatePages(to: folder)
                : await state.export.exportSeparatePages(state.outputCards, to: folder)
        case .photosFolder: await state.photos.save(to: folder)
        case .documentsFolder: await state.documents.save(to: folder)
        case .files, .existingPDF, .saveAgainFolder: []
        }
    }

    /// True while the current request is one of `kinds`; closing the panel clears it.
    private func isRequest(_ kinds: ImportRequest...) -> Binding<Bool> {
        Binding(
            get: { state.export.importRequest.map { kinds.contains($0) } ?? false },
            set: { if !$0 { state.export.importRequest = nil } }
        )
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
        #if canImport(AppKit)
        NSWorkspace.shared.activateFileViewerSelecting(urls)
        #endif
    }
}
