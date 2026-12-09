import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func clearAllRemovesEverythingAndKeepsTheShareFolder() async throws {
    let state = AppState()
    let image = try makeImage()
    let side = SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    state.batch.session.items = [BatchItem(front: side), BatchItem(front: side)]
    state.batch.session.phase = .done
    state.batch.commitCards()
    let cardIDs = state.deck.cards.map(\.id)
    try await state.photos.importImages([image])
    try await state.documents.importImages([image])

    let folder = FileManager.default.temporaryDirectory.appending(path: "ClearAllTests.\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: folder) }
    let share = folder.appending(path: "share", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: share, withIntermediateDirectories: true)
    try Data("card".utf8).write(to: share.appending(path: "Scan.pdf"))
    try Data("card".utf8).write(to: folder.appending(path: "left.pdf"))
    state.lastShareFolder = share
    // The last save's name may be the holder's; Clear All forgets it.
    _ = await state.export.exportSeparatePages(state.deck.cards, to: folder)
    #expect(state.export.lastSave != nil)

    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    state.deleteSelection(undoManager: undo)
    undo.endUndoGrouping()
    #expect(undo.canUndo)

    #expect(state.canClearAll)
    state.clearAll(undoManager: undo, temporaryFolder: folder)

    #expect(state.batch.session.items.isEmpty)
    #expect(state.batch.session.phase == .fronts)
    #expect(state.deck.cards.count == 1)
    #expect(state.deck.cards.allSatisfy { $0.images.isEmpty && !cardIDs.contains($0.id) })
    #expect(state.photos.photos.isEmpty)
    #expect(state.documents.pages.isEmpty)
    #expect(!undo.canUndo)
    #expect(state.export.lastSave == nil)
    let left = try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false))
    #expect(left == ["share"])
    #expect(FileManager.default.fileExists(atPath: share.appending(path: "Scan.pdf").path(percentEncoded: false)))
}

@MainActor
@Test func clearAllWaitsForTheSavePanel() {
    let state = AppState()
    #expect(state.canClearAll)
    state.export.exportRequest = PDFExport(data: Data("card".utf8), fileName: "Scan", summary: "")
    #expect(!state.canClearAll)
    state.export.exportRequest = nil
    #expect(state.canClearAll)
}

private func makeImage() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}
