import Foundation
import BeamScanCore

struct DocumentPage: Identifiable, Sendable {
    let id = UUID()
    var image: ScanImage
    var thumbnail: ScanImage?
    /// The page as scanned, before any crop or turn; nil while `image` is still that scan.
    var original: ScanImage?
    /// The crop placed by hand on `original` (pixels, top-left origin: top-left, top-right, bottom-right, bottom-left).
    var corners: [CGPoint]?
    /// Quarter turns clockwise since the scan; a crop of `original` turns them again.
    var turns = 0

    /// The scan the crop editor shows.
    var source: ScanImage { original ?? image }
}

/// Pages belong to documents mode and never pass through card extraction or recognition.
@MainActor
@Observable
final class DocumentsController {
    private(set) var pages: [DocumentPage] = []
    private(set) var isEditing = false
    private(set) var isExporting = false
    var exportRequest: PDFExport?
    var format = SaveFormat.pdf
    /// As PDF: one PDF per page into a folder instead of one PDF for all.
    var separateFiles = false
    /// The save panel's starting folder: the picked PDF's folder while adding to it, else the panel's default.
    private(set) var exportFolder: URL?
    private let scanner: ScanController
    private let connection: ScannerConnection
    private let settings: OutputSettings
    private let board: StatusBoard

    init(scanner: ScanController, connection: ScannerConnection, settings: OutputSettings, board: StatusBoard) {
        self.scanner = scanner
        self.connection = connection
        self.settings = settings
        self.board = board
    }

    var canEdit: Bool { !scanner.isScanning && !isEditing && !isExporting }
    var canSave: Bool { canEdit && !pages.isEmpty }

    var selectedID: UUID?

    func restoreDeleted(_ entry: DocumentPage, at index: Int) {
        guard canEdit else { return }
        pages.insert(entry, at: min(index, pages.count))
        selectedID = entry.id
    }

    /// Most pages one documents session keeps; memory use grows with every page (about 35 MB each at 300 dpi).
    static let maxPages = 200

    /// Imports as many of `images` as the session has room for; the rest are not imported, and the user is told.
    func importImages(_ images: [ScanImage]) async throws {
        let room = max(0, Self.maxPages - pages.count)
        if images.count > room { board.warning = loc("Only the first 200 pages were kept.") }
        for image in images.prefix(room) {
            let thumbnail = try await scanner.processor.documentThumbnail(image)
            pages.append(DocumentPage(image: image, thumbnail: thumbnail))
        }
        selectedID = pages.last?.id
    }

    func scan(from source: ScanInputSource = .feeder) async {
        guard canEdit else { return }
        await scanner.run(.front, status: loc("Scan Documents")) {
            let client = ESCLClient(
                baseURL: try await self.connection.baseURL(), requestTimeout: ESCLClient.multiPageTimeout,
                scannerID: self.connection.trustID
            )
            let caps = try await self.connection.resolvedCapabilities(client)
            let dpi = source == .feeder ? Documents.feederDPI(self.settings.dpi, capabilities: caps)
                : caps.clampedDPI(min(self.settings.dpi, 600))
            self.scanner.enter(.scanning)
            if source == .feeder {
                try Documents.validateFeeder(caps)
                var feederCaps = caps
                feederCaps.colorModes = caps.feederColorModes
                feederCaps.documentFormats = caps.feederDocumentFormats
                try await client.scanFeeder(
                    dpi: dpi, color: try ScanController.color(self.settings.color, supportedBy: feederCaps), capabilities: caps,
                    brightness: self.settings.brightness, contrast: self.settings.contrast, onBusy: self.scanner.busyReporter
                ) { [self] data in
                    try await append(data, dpi: dpi)
                }
            } else {
                let intent: ScanIntent = caps.intents.contains("Document") ? .documentPage
                    : (caps.intents.contains("TextAndGraphic") ? .document : .automatic)
                let data = try await client.scanPlaten(
                    dpi: dpi, color: try ScanController.color(self.settings.color, supportedBy: caps), capabilities: caps,
                    intent: intent, brightness: self.settings.brightness, contrast: self.settings.contrast,
                    onBusy: self.scanner.busyReporter
                )
                try await self.append(data, dpi: dpi)
            }
            self.scanner.enter(.processing)
            self.board.status = loc("Ready")
        }
    }

    private func append(_ data: Data, dpi: Int) async throws {
        // The feeder stops at the limit: the page is not kept, the job is cancelled, and the user is told.
        guard pages.count < Self.maxPages else {
            board.warning = loc("Only the first 200 pages were kept.")
            scanner.cancel()
            throw CancellationError()
        }
        let image = try await scanner.processor.load(data, dpi: Double(dpi))
        let thumbnail = try await scanner.processor.documentThumbnail(image)
        try Task.checkCancellation()
        pages.append(DocumentPage(image: image, thumbnail: thumbnail))
    }

    func delete(_ id: DocumentPage.ID) {
        guard canEdit else { return }
        pages.removeAll { $0.id == id }
    }

    /// Clear All: every page leaves.
    func removeAll() {
        guard canEdit else { return }
        pages = []
        selectedID = nil
    }

    /// Moves a page one place earlier (-1) or later (+1); undoable through `undoManager`.
    func move(_ id: DocumentPage.ID, by offset: Int, undoManager: UndoManager? = nil) {
        guard canEdit, let index = pages.firstIndex(where: { $0.id == id }), pages.indices.contains(index + offset) else { return }
        pages.swapAt(index, index + offset)
        undoManager?.registerUndo(withTarget: self) { target in
            guard target.canEdit else {
                target.board.status = loc("This change can no longer be undone.")
                return
            }
            target.move(id, by: -offset, undoManager: undoManager)
        }
        // While undoing, the redo entry keeps the name of the original move.
        let original = undoManager?.isUndoing == true ? -offset : offset
        undoManager?.setActionName(original < 0 ? loc("Move Page Earlier") : loc("Move Page Later"))
    }

    /// Changes a page with `change`; undo puts the whole previous page back. False when the page is gone.
    @discardableResult
    func update(_ id: DocumentPage.ID, undoManager: UndoManager? = nil, _ change: (inout DocumentPage) -> Void) -> Bool {
        guard let index = pages.firstIndex(where: { $0.id == id }) else { return false }
        let previous = pages[index]
        change(&pages[index])
        undoManager?.registerUndo(withTarget: self) { target in
            guard target.canEdit else {
                target.board.status = loc("This change can no longer be undone.")
                return
            }
            target.update(id, undoManager: undoManager) { $0 = previous }
        }
        return true
    }

    /// Cuts the page out of its scan along `corners`, keeping its turns; undoable.
    func crop(_ id: DocumentPage.ID, corners: [CGPoint], undoManager: UndoManager? = nil) async {
        guard canEdit, let page = pages.first(where: { $0.id == id }) else { return }
        isEditing = true
        defer { isEditing = false }
        do {
            guard let cut = await scanner.processor.cut(page.source, corners: corners, turns: page.turns) else { return }
            let thumbnail = try await scanner.processor.documentThumbnail(cut)
            let changed = update(id, undoManager: undoManager) {
                $0.original = page.source
                $0.corners = corners
                $0.image = cut
                $0.thumbnail = thumbnail
            }
            if changed { undoManager?.setActionName(loc("Crop")) }
        } catch { board.present(error) }
    }

    func rotate(_ id: DocumentPage.ID, undoManager: UndoManager? = nil) async {
        guard canEdit, let source = pages.first(where: { $0.id == id })?.image else { return }
        isEditing = true
        defer { isEditing = false }
        do {
            // Undo can insert pages while we await, so indices shift. Re-resolve the page by id after each await.
            guard let rotated = try await scanner.processor.rotateDocument(source) else { return }
            let thumbnail = try await scanner.processor.documentThumbnail(rotated)
            // A skipped edit registers nothing, so the name would land on the previous undo entry.
            let changed = update(id, undoManager: undoManager) {
                $0.original = $0.source
                $0.turns = ($0.turns + 1) % 4
                $0.image = rotated
                $0.thumbnail = thumbnail
            }
            if changed { undoManager?.setActionName(loc("Rotate 90°")) }
        } catch { board.present(error) }
    }

    func savePDF() async {
        guard canSave else { return }
        isExporting = true
        defer { isExporting = false }
        do {
            let data = try await pagesPDF(password: settings.pdfPassword)
            exportFolder = nil
            exportRequest = PDFExport(data: data, fileName: "Documents_" + Date.now.formatted(.iso8601.year().month().day()),
                                      summary: loc("Documents"))
        } catch { board.present(error) }
    }

    /// Saves a new PDF holding the pages of `source` and then the scanned pages; `source` itself is only read.
    func addToExistingPDF(_ source: URL) async {
        guard canSave else { return }
        isExporting = true
        defer { isExporting = false }
        do {
            let password = settings.pdfPassword
            // Encrypted like a normal save, so the scans never sit unencrypted in the temp folder.
            let scans = try await pagesPDF(password: password)
            // Off the main actor: the picked file may be large or on a slow volume.
            let data = try await scanner.processor.run { try PDFMerge.combined(Self.read(source), then: scans, password: password) }
            exportFolder = source.deletingLastPathComponent()
            exportRequest = PDFExport(data: data, fileName: loc("\(source.deletingPathExtension().lastPathComponent) + scans"),
                                      summary: loc("Documents"))
        } catch { board.present(error) }
    }

    private nonisolated static func read(_ url: URL) throws -> Data {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        return try Data(contentsOf: url)
    }

    /// Every page on the chosen paper, at real size or filling it; the same for saving, sharing and adding to a PDF.
    var outputPages: [OutputPage] { settings.pages(for: pages.map(\.image)) }

    /// Saving as one PDF goes through the save panel; images and one PDF per page go into a folder.
    var savesToFolder: Bool { format != .pdf || (separateFiles && pages.count > 1) }

    /// Writes one file per page into `folder` as `Page_<date>_<n>`, never overwriting a file; returns the files.
    func save(to folder: URL) async -> [URL] {
        guard canSave else { return [] }
        isExporting = true
        defer { isExporting = false }
        let images = pages.map(\.image), output = outputPages, stamp = PhotoNaming.dateStamp(.now)
        let format = format, settings = settings, processor = scanner.processor
        return await FolderWriter.write(
            count: images.count, in: folder, board: board, name: { "Page_\(stamp)_\($0).\(format.fileExtension)" },
            write: { index, url in
                if let image = format.imageFormat {
                    try await processor.writePhoto(images[index], format: image, to: url)
                } else {
                    try await processor.writePDF([output[index]], to: url, limit: settings.fileSizeLimit,
                                                 searchable: settings.searchablePDF, grayscale: settings.blackAndWhite,
                                                 password: settings.pdfPassword)
                }
            }
        )
    }

    func folderNotChosen() {
        board.report(loc("No folder chosen. You can try again with “Save to Folder…”."))
    }

    private func pagesPDF(password: String) async throws -> Data {
        try await scanner.processor.pdfData(outputPages, limit: settings.fileSizeLimit, searchable: settings.searchablePDF,
                                                   grayscale: settings.blackAndWhite, password: password)
    }

    func finishExport(_ result: Result<URL, any Error>) {
        exportRequest = nil
        exportFolder = nil
        switch result {
        case .success(let url):
            board.report(loc("Saved: \(url.lastPathComponent)"))
            Finder.reveal([url])
        case .failure(let error): board.present(error)
        }
    }
}
