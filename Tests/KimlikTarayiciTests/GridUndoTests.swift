import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func documentMoveAndImageChangeUndoAndRedo() throws {
    let suite = "GridUndoTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let documents = makeControllers(defaults).documents
    let undo = UndoManager()
    undo.groupsByEvent = false
    let first = DocumentPage(image: try makeImage(), thumbnail: nil)
    let second = DocumentPage(image: try makeImage(), thumbnail: nil)
    documents.restoreDeleted(first, at: 0)
    documents.restoreDeleted(second, at: 1)

    undo.beginUndoGrouping()
    documents.move(second.id, by: -1, undoManager: undo)
    undo.endUndoGrouping()
    #expect(documents.pages.map(\.id) == [second.id, first.id])
    #expect(undo.undoActionName == loc("Move Page Earlier"))
    undo.undo()
    #expect(documents.pages.map(\.id) == [first.id, second.id])
    #expect(undo.redoActionName == loc("Move Page Earlier"))
    undo.redo()
    #expect(documents.pages.map(\.id) == [second.id, first.id])

    let original = first.image.cgImage
    undo.beginUndoGrouping()
    let replacement = try makeImage()
    documents.update(first.id, undoManager: undo) { $0.image = replacement }
    undo.endUndoGrouping()
    #expect(documents.pages[1].image.cgImage !== original)
    undo.undo()
    #expect(documents.pages[1].image.cgImage === original)
}

@MainActor
@Test func photoMoveAndReplaceUndoAndRedo() throws {
    let suite = "GridUndoTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let photos = makeControllers(defaults).photos
    let undo = UndoManager()
    undo.groupsByEvent = false
    let first = try makePhoto()
    let second = try makePhoto()
    photos.restoreDeleted(first, at: 0)
    photos.restoreDeleted(second, at: 1)

    undo.beginUndoGrouping()
    photos.move(first.id, by: 1, undoManager: undo)
    undo.endUndoGrouping()
    #expect(photos.photos.map(\.id) == [second.id, first.id])
    #expect(undo.undoActionName == loc("Move Photo Later"))
    photos.move(first.id, by: 1, undoManager: nil)
    #expect(photos.photos.map(\.id) == [second.id, first.id])
    undo.undo()
    #expect(photos.photos.map(\.id) == [first.id, second.id])

    let turned = try makePhoto()
    photos.selectedID = first.id
    undo.beginUndoGrouping()
    photos.replace(first.id, with: turned, undoManager: undo)
    undo.endUndoGrouping()
    #expect(photos.photos.map(\.id) == [turned.id, second.id])
    #expect(photos.selectedID == turned.id)
    undo.undo()
    #expect(photos.photos.map(\.id) == [first.id, second.id])
    #expect(photos.selectedID == first.id)
    undo.redo()
    #expect(photos.photos.map(\.id) == [turned.id, second.id])
    // A photo that is gone is not replaced, and nothing is registered to rename.
    #expect(!photos.replace(UUID(), with: try makePhoto(), undoManager: undo))
    #expect(makeControllers(defaults).documents.update(UUID()) { _ in } == false)
}

@MainActor
private func makeControllers(_ defaults: UserDefaults) -> (photos: PhotosController, documents: DocumentsController) {
    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let connection = ScannerConnection(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
    let export = ExportService(deck: deck, settings: settings, board: board)
    let photos = PhotosController(scanner: scanner, connection: connection, settings: settings, board: board, export: export)
    let documents = DocumentsController(scanner: scanner, connection: connection, settings: settings, board: board)
    return (photos, documents)
}

private func makePhoto() throws -> ScannedPhoto {
    let image = try makeImage()
    return ScannedPhoto(image: image, thumbnail: image.cgImage, foundEdges: true)
}

private func makeImage() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}
