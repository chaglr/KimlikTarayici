import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func removingASavedBatchCardDropsItFromThePageAndUndoBringsItBack() throws {
    let suite = "BatchCardEditTests.\(UUID().uuidString)"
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

    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    let front = SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    batch.session.items = [BatchItem(front: front), BatchItem(front: front), BatchItem(front: front)]
    batch.session.phase = .done
    batch.commitCards()
    let itemIDs = batch.session.items.map(\.id)
    let cardIDs = batch.session.committedCardIDs

    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    batch.remove(itemIDs[1], undoManager: undo)
    undo.endUndoGrouping()
    #expect(batch.session.items.map(\.id) == [itemIDs[0], itemIDs[2]])
    #expect(batch.session.committedCardIDs == [cardIDs[0], cardIDs[2]])
    #expect(deck.cards.map(\.id) == [cardIDs[0], cardIDs[2]])
    #expect(deck.cards.last?.label == loc("Card 2"))

    undo.undo()
    #expect(batch.session.items.map(\.id) == itemIDs)
    #expect(deck.cards.map(\.id) == cardIDs)
    #expect(deck.cards.last?.label == loc("Card 3"))

    // The backs still to come pair by order, so no card can leave the batch then.
    batch.session.phase = .backs
    batch.remove(itemIDs[0], undoManager: nil)
    #expect(batch.session.items.count == 3)
}

@Test func removalMovesTheFocusToTheNextCardOrClosesIt() {
    let ids = [UUID(), UUID(), UUID()]
    #expect(CardFocus(itemID: ids[1], side: .back).afterRemoval(from: ids) == CardFocus(itemID: ids[2]))
    #expect(CardFocus(itemID: ids[2]).afterRemoval(from: ids) == CardFocus(itemID: ids[1]))
    #expect(CardFocus(itemID: ids[0]).afterRemoval(from: [ids[0]]) == nil)
}
