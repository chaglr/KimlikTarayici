import CoreGraphics
import Foundation
import KimlikCore
import PDFKit
import Testing
@testable import KimlikTarayici

// Behaviour: Documents and Photos save as PDF or as image files, one file for all or one per page, into a folder,
// never overwriting a file already there.
// Module: KimlikTarayici, DocumentsController.save(to:), PhotosController.save(to:), FolderWriter.
// Instruction: Documents and Photos get the save-format and size choices ID cards have.

@MainActor
@Suite(.serialized) struct FolderSaveTests {
    @Test func documentPagesSaveAsImagesOrOnePDFEach() async throws {
        let app = try TestApp()
        defer { app.tearDown() }
        try await app.documents.importImages([try image(), try image()])

        app.documents.format = .jpeg
        let jpegs = await app.documents.save(to: app.folder)
        #expect(jpegs.map(\.pathExtension) == ["jpg", "jpg"])

        app.documents.format = .pdf
        app.documents.separateFiles = true
        #expect(app.documents.savesToFolder)
        let pdfs = await app.documents.save(to: app.folder)
        #expect(pdfs.count == 2 && pdfs.allSatisfy { PDFDocument(url: $0)?.pageCount == 1 })
        // Nothing written before is overwritten, and no hidden part file is left.
        let names = try FileManager.default.contentsOfDirectory(atPath: app.folder.path)
        #expect(names.count == 4 && !names.contains { $0.hasPrefix(".") })
    }

    @Test func photosSaveAsOnePDFOrOnePerPhoto() async throws {
        let app = try TestApp()
        defer { app.tearDown() }
        try await app.photos.importImages([try image(), try image(), try image()])

        app.photos.format = .pdf
        let one = await app.photos.save(to: app.folder)
        #expect(one.count == 1 && PDFDocument(url: one[0])?.pageCount == 3)
        let again = await app.photos.save(to: app.folder)
        #expect(again.count == 1 && again != one)

        app.photos.separateFiles = true
        let each = await app.photos.save(to: app.folder)
        #expect(each.count == 3 && each.allSatisfy { $0.pathExtension == "pdf" })
    }

    @Test func pdfPagesUseThePaperAndFill() throws {
        let suite = "FolderSaveTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settings = OutputSettings(defaults: defaults)
        let page = try image()
        #expect(settings.pages(for: [page]).first?.layout.scale == 1)
        settings.fillsPage = true
        #expect((settings.pages(for: [page]).first?.layout.scale ?? 0) > 1)
    }
}

@MainActor
private struct TestApp {
    let suite = "FolderSaveTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let documents: DocumentsController
    let photos: PhotosController
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
        let board = StatusBoard()
        let settings = OutputSettings(defaults: defaults)
        let connection = ScannerConnection(defaults: defaults)
        let deck = CardDeck(board: board, settings: settings)
        let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
        let export = ExportService(deck: deck, settings: settings, board: board)
        documents = DocumentsController(scanner: scanner, connection: connection, settings: settings, board: board)
        photos = PhotosController(scanner: scanner, connection: connection, settings: settings, board: board, export: export)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        try? FileManager.default.removeItem(at: folder)
    }
}

/// A 50 × 30 mm grey image at 150 dpi.
private func image() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 295, height: 177, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.setFillColor(gray: 0.6, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 295, height: 177))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 150)
}

/// Share gives what Save would: photos as one PDF when PDF is chosen, document pages as images when an image format is.
@MainActor
@Test func shareFollowsTheChosenFormat() async throws {
    let state = AppState()
    let mode = state.scanMode
    defer { state.scanMode = mode }

    state.scanMode = .photos
    try await state.photos.importImages([try image(), try image()])
    state.photos.format = .pdf
    await state.prepareShare()
    #expect(state.shareURLs.map(\.pathExtension) == ["pdf"])
    #expect(PDFDocument(url: try #require(state.shareURLs.first))?.pageCount == 2)

    state.scanMode = .documents
    try await state.documents.importImages([try image(), try image()])
    state.documents.format = .tiff
    await state.prepareShare()
    #expect(state.shareURLs.map(\.pathExtension) == ["tif", "tif"])
}

/// A page or photo cropped after it was rotated keeps the rotation; undo puts the whole page back.
@MainActor
@Test func cropAfterRotateKeepsTheTurn() async throws {
    let app = try TestApp()
    defer { app.tearDown() }
    let undo = UndoManager()
    undo.groupsByEvent = false
    // 295 × 177 px: three fifths of the width is 177 px, so the cut is square only if the turn was lost.
    let corners = [CGPoint(x: 0, y: 0), CGPoint(x: 177, y: 0), CGPoint(x: 177, y: 100), CGPoint(x: 0, y: 100)]

    try await app.documents.importImages([try image()])
    let id = try #require(app.documents.pages.first?.id)
    await app.documents.rotate(id)
    undo.beginUndoGrouping()
    await app.documents.crop(id, corners: corners, undoManager: undo)
    undo.endUndoGrouping()
    let page = try #require(app.documents.pages.first)
    #expect(abs(page.image.pixelSize.width - 100) <= 2 && abs(page.image.pixelSize.height - 177) <= 2)
    #expect(page.corners == corners && page.source.pixelSize == CGSize(width: 295, height: 177))
    undo.undo()
    #expect(app.documents.pages.first?.image.pixelSize == CGSize(width: 177, height: 295))
    #expect(app.documents.pages.first?.corners == nil)

    try await app.photos.importImages([try image()])
    let photoID = try #require(app.photos.photos.first?.id)
    await app.photos.rotate(photoID)
    await app.photos.crop(try #require(app.photos.photos.first?.id), corners: corners)
    let photo = try #require(app.photos.photos.first)
    #expect(abs(photo.image.pixelSize.width - 100) <= 2 && abs(photo.image.pixelSize.height - 177) <= 2)
}
