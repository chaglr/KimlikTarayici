import CoreGraphics
import Foundation
import KimlikCore

/// One photo of the Photos mode, at full scan resolution.
struct ScannedPhoto: Identifiable, Sendable {
    let id = UUID()
    let image: ScanImage
    /// Downsampled `image` for the workspace grid.
    let thumbnail: CGImage
    /// False when no outline was found and the photo is the region (or glass) as scanned.
    let foundEdges: Bool
}

/// Photos mode: every photo on the glass is located in a preview, then scanned on its own at the scanner's
/// highest resolution in colour, straightened, and saved as one file per photo.
@MainActor
@Observable
final class PhotosController {
    private(set) var photos: [ScannedPhoto] = []
    var format = PhotoFormat.jpeg
    /// Where the photos were saved last; nil until saved.
    private(set) var savedFolder: URL?
    /// True while photos are written to a folder; Clear All waits for it.
    private(set) var isSaving = false
    private(set) var scanDate = Date.now

    private let scanner: ScanController
    private let connection: ScannerConnection
    private let board: StatusBoard
    private let export: ExportService
    let limits = PhotoSizeLimits.standard

    init(scanner: ScanController, connection: ScannerConnection, board: StatusBoard, export: ExportService) {
        self.scanner = scanner
        self.connection = connection
        self.board = board
        self.export = export
    }

    static var instruction: String {
        loc("Place the photos face down on the glass, at least 1 cm apart and 3–5 mm in from the edges.")
    }

    var canScan: Bool { scanner.canStart }
    var canSave: Bool { !photos.isEmpty && !scanner.isScanning }

    var selectedID: UUID?

    func restoreDeleted(_ entry: ScannedPhoto, at index: Int) {
        photos.insert(entry, at: min(index, photos.count))
        savedFolder = nil
        selectedID = entry.id
    }

    func importImages(_ images: [ScanImage]) async throws {
        for image in images {
            let thumbnail = try await scanner.processor.run { image.thumbnail(maxPixelSize: ImageProcessor.thumbnailPixels) }
            photos.append(ScannedPhoto(image: image, thumbnail: thumbnail, foundEdges: false))
            savedFolder = nil
        }
        selectedID = photos.last?.id
    }

    /// "Scan Photos": replaces the current photos with the ones on the glass.
    func scanPhotos() async {
        guard canScan else { return }
        await scanner.run(.front, status: loc("Scanning photos… Do not open the lid.")) {
            try await self.performScan()
        }
    }

    /// Turns one photo a quarter turn clockwise; undoable through `undoManager`.
    func rotate(_ photoID: ScannedPhoto.ID, undoManager: UndoManager? = nil) async {
        guard !scanner.isScanning, let photo = photos.first(where: { $0.id == photoID }),
              let turned = await scanner.processor.rotatedPhoto(photo) else { return }
        // A skipped replace registers nothing, so the name would land on the previous undo entry.
        if replace(photoID, with: turned, undoManager: undoManager) { undoManager?.setActionName(loc("Rotate 90°")) }
    }

    /// Puts `replacement` in place of a photo, keeping the selection on it; undo puts the photo back.
    /// False when the photo is gone or a scan is running.
    @discardableResult
    func replace(_ photoID: ScannedPhoto.ID, with replacement: ScannedPhoto, undoManager: UndoManager? = nil) -> Bool {
        guard !scanner.isScanning, let index = photos.firstIndex(where: { $0.id == photoID }) else { return false }
        let previous = photos[index]
        photos[index] = replacement
        if selectedID == photoID { selectedID = replacement.id }
        savedFolder = nil
        undoManager?.registerUndo(withTarget: self) { $0.replace(replacement.id, with: previous, undoManager: undoManager) }
        return true
    }

    /// Moves a photo one place earlier (-1) or later (+1); undoable through `undoManager`.
    func move(_ photoID: ScannedPhoto.ID, by offset: Int, undoManager: UndoManager? = nil) {
        guard !scanner.isScanning, let index = photos.firstIndex(where: { $0.id == photoID }),
              photos.indices.contains(index + offset) else { return }
        photos.swapAt(index, index + offset)
        savedFolder = nil
        undoManager?.registerUndo(withTarget: self) { $0.move(photoID, by: -offset, undoManager: undoManager) }
        // While undoing, the redo entry keeps the name of the original move.
        let original = undoManager?.isUndoing == true ? -offset : offset
        undoManager?.setActionName(original < 0 ? loc("Move Photo Earlier") : loc("Move Photo Later"))
    }

    func remove(_ photoID: ScannedPhoto.ID) {
        guard !scanner.isScanning else { return }
        photos.removeAll { $0.id == photoID }
        savedFolder = nil
    }

    /// Clear All: every photo leaves.
    func removeAll() {
        photos = []
        selectedID = nil
        savedFolder = nil
    }

    /// Asks the window for the folder that receives one file per photo.
    func requestSave() {
        guard canSave else { return }
        export.importRequest = .photosFolder
    }

    func folderNotChosen() {
        board.report(loc("No folder chosen. You can try again with “Save Photos…”."))
    }

    /// Writes every photo into `folder` as `Photo_<date>_<n>`, never overwriting a file; returns the files.
    func save(to folder: URL) async -> [URL] {
        guard canSave else { return [] }
        isSaving = true
        defer { isSaving = false }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        let format = format
        let names = PhotoNaming.uniqueNames(count: photos.count, date: scanDate, format: format) { name in
            FileManager.default.fileExists(atPath: folder.appending(path: name).path)
        }
        var written: [URL] = []
        var failures: [String] = []
        board.status = loc("Saving photos…")
        for (photo, name) in zip(photos, names) {
            let target = folder.appending(path: name)
            // Write under a hidden name, then move into place: no half-written files.
            let partial = folder.appending(path: ".\(UUID().uuidString).part")
            do {
                try await scanner.processor.writePhoto(photo.image, format: format, to: partial)
                try FileManager.default.moveItem(at: partial, to: target)
                written.append(target)
            } catch {
                try? FileManager.default.removeItem(at: partial)
                failures.append(name)
                if error is CancellationError { break }
            }
        }
        if !written.isEmpty {
            savedFolder = folder
            board.report(loc("Saved: \(written.map(\.lastPathComponent).formatted(.list(type: .and)))"))
        }
        if !failures.isEmpty {
            board.warning = loc("Not saved: \(failures.formatted(.list(type: .and)))")
            if written.isEmpty { board.report(loc("Saving failed.")) }
        }
        return written
    }

    // MARK: - Private

    private func performScan() async throws {
        let processor = scanner.processor
        let client = try await connection.client()
        let caps = try await connection.resolvedCapabilities(client)
        let color = try ScanController.color(.color, supportedBy: caps)
        scanner.enter(.preview)
        board.status = loc("Photos: scanning a quick preview…")
        let preview = try await scanner.previewImage(client, caps: caps)
        scanner.enter(.locating)
        let analysis = try await processor.analysePhotos(preview, limits: limits, profile: connection.scannerProfile)
        let jobs = PhotoScan.jobs(for: analysis.photos, previewDPI: preview.dpi, capabilities: caps)
        var notes = analysis.warnings.map(\.message)
        if analysis.photos.isEmpty {
            notes.append(loc("No photo found on the glass, so the whole glass was scanned. Leave at least 1 cm between photos."))
        }
        board.status = analysis.photos.isEmpty
            ? loc("No photo found, scanning the whole glass at \(jobs.first?.dpi ?? 0) dpi…")
            : loc("Photos found: \(analysis.photos.count). Scanning each one at \(jobs.first?.dpi ?? 0) dpi…")
        var scanned: [ScannedPhoto] = []
        for (index, job) in jobs.enumerated() {
            if jobs.count > 1 {
                scanner.beginItem(loc("Photo \(index + 1) of \(jobs.count)"))
            } else {
                scanner.enter(.scanning)
            }
            scanner.expectScan(of: job.previewRect, in: preview, dpi: job.dpi, showing: analysis.photos)
            // A high-resolution region can take minutes before the first byte arrives.
            let photoClient = ESCLClient(
                baseURL: client.baseURL, requestTimeout: PhotoScan.requestTimeout(forDPI: job.dpi), scannerID: client.scannerID
            )
            let data = try await photoClient.scanPlaten(
                dpi: job.dpi, color: color, capabilities: caps, region: job.region, intent: .photo, onBusy: scanner.busyReporter
            )
            scanner.enter(.processing)
            let photo = try await processor.photo(from: data, dpi: job.dpi, extract: job.region != nil, limits: limits)
            if job.region != nil, !photo.foundEdges {
                notes.append(loc("Photo \(index + 1): edge not found; it is kept as scanned, with some glass around it."))
            }
            if let rect = job.previewRect, !AutoCrop.touchedEdges(rect, of: preview).isEmpty {
                notes.append(loc("Photo \(index + 1) touches the edge of the glass, so that side may be cut off."))
            }
            scanned.append(photo)
        }
        photos = scanned
        scanDate = .now
        savedFolder = nil
        board.status = loc("Photos scanned: \(scanned.count).") + " " + loc("Check them, then click “Save Photos…”.")
        board.warning = notes.isEmpty ? nil : notes.joined(separator: "\n")
    }
}

extension ImageProcessor {
    func analysePhotos(
        _ preview: ScanImage, limits: PhotoSizeLimits, profile: ScannerProfile
    ) async throws -> (photos: [CGRect], warnings: [AutoCrop.GlassWarning]) {
        try await run { PhotoScan.analyse(preview, limits: limits, profile: profile) }
    }

    /// Decodes a photo scan and, for a region scan, cuts the photo out straight; full resolution throughout.
    func photo(from data: Data, dpi: Int, extract: Bool, limits: PhotoSizeLimits) async throws -> ScannedPhoto {
        try await run {
            let scan = try ImageLoader.load(data, dpi: Double(dpi))
            let photo = extract ? PhotoScan.extractPhoto(from: scan, limits: limits) : nil
            let image = photo?.image ?? scan
            return ScannedPhoto(
                image: image, thumbnail: image.thumbnail(maxPixelSize: Self.thumbnailPixels), foundEdges: photo?.foundEdges ?? false
            )
        }
    }

    func rotatedPhoto(_ photo: ScannedPhoto) async -> ScannedPhoto? {
        try? await run {
            photo.image.rotatedClockwise().map {
                ScannedPhoto(image: $0, thumbnail: $0.thumbnail(maxPixelSize: Self.thumbnailPixels), foundEdges: photo.foundEdges)
            }
        }
    }

    func writePhoto(_ image: ScanImage, format: PhotoFormat, to url: URL) async throws {
        try await run {
            guard let data = image.photoData(format) else { throw CocoaError(.fileWriteUnknown) }
            try data.write(to: url)
        }
    }
}
