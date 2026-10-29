import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func startOverThenUndoRestoresBatchAndCards() throws {
    let suite = "BatchStartOverTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let connection = ScannerConnection(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
    let export = ExportService(deck: deck, settings: settings, board: board, defaults: defaults)
    let batch = BatchController(
        scanner: scanner, connection: connection, settings: settings, deck: deck, board: board, export: export
    )

    let image = try makeImage()
    let front = SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    batch.session.items = [BatchItem(front: front), BatchItem(front: front)]
    batch.session.phase = .done
    batch.commitCards()
    let cardIDs = deck.cards.map(\.id)
    let itemIDs = batch.session.items.map(\.id)
    deck.selectedCardID = cardIDs.last

    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    batch.startOver(undoManager: undo)
    undo.endUndoGrouping()
    #expect(batch.session.items.isEmpty)
    #expect(batch.session.phase == .fronts)
    #expect(!deck.cards.contains { cardIDs.contains($0.id) })

    undo.undo()
    #expect(batch.session.items.map(\.id) == itemIDs)
    #expect(batch.session.phase == .done)
    #expect(deck.cards.map(\.id) == cardIDs)
    #expect(deck.selectedCardID == cardIDs.last)
}

@MainActor
@Test func noticeLastsUntilTheNextStatus() {
    let board = StatusBoard()
    board.report("Saved")
    #expect(board.notice == "Saved")
    #expect(board.status == "Saved")
    board.status = "Next step"
    #expect(board.notice == nil)
}

private func makeImage() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}
