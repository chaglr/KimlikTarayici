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

@MainActor
@Test func batchUndoStepsBackInOrderAndNeverOverwritesALaterEdit() throws {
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

    func side() throws -> SideImage {
        let context = try #require(CGContext(
            data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    }
    batch.session.items = [BatchItem(front: try side()), BatchItem(front: try side()), BatchItem(front: try side())]
    batch.session.phase = .done
    batch.commitCards()
    let itemIDs = batch.session.items.map(\.id)
    let undo = UndoManager()
    undo.groupsByEvent = false

    // Delete, then an undoable edit (as a rotation registers it): Undo takes back the edit first, then the delete.
    undo.beginUndoGrouping()
    batch.remove(itemIDs[0], undoManager: undo)
    undo.endUndoGrouping()
    let unturned = batch.session.items[0].front.current.cgImage
    undo.beginUndoGrouping()
    let before = batch.snapshot
    batch.session.items[0].front = try side()
    batch.registerUndo(to: before, named: "Rotate", undoManager: undo)
    undo.endUndoGrouping()
    undo.undo()
    #expect(batch.session.items[0].front.current.cgImage === unturned)
    undo.redo()
    #expect(batch.session.items[0].front.current.cgImage !== unturned)
    undo.undo()
    undo.undo()
    #expect(batch.session.items.map(\.id) == itemIDs)

    // An edit Undo does not know about (a new scan) stays; the stale entry only says so.
    undo.beginUndoGrouping()
    batch.startOver(undoManager: undo)
    undo.endUndoGrouping()
    batch.session.items = [BatchItem(front: try side())]
    let newFronts = batch.session.items.map(\.id)
    undo.undo()
    #expect(batch.session.items.map(\.id) == newFronts)
    #expect(board.status == loc("This change can no longer be undone."))
}

@MainActor
@Test func croppingABatchSideKeepsTheSavedCardInStepMeasuresItAndUndoes() async throws {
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

    func side() throws -> SideImage {
        let context = try #require(CGContext(
            data: nil, width: 1200, height: 800, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    }
    // An ID-1 card is 85.6 × 54 mm, about 1011 × 638 pixels at 300 dpi.
    let rect = CGRect(x: 50, y: 40, width: 1011, height: 638)

    batch.session.items = [BatchItem(front: try side()), BatchItem(front: try side())]
    batch.session.phase = .done
    let itemIDs = batch.session.items.map(\.id)

    // Not saved yet: the batch item itself is cropped and measured.
    await batch.crop(itemIDs[0], side: .front, to: rect, undoManager: nil)
    let unsaved = batch.session.items[0].front
    #expect(unsaved.current.pixelSize == CGSize(width: 1011, height: 638))
    let size = try #require(unsaved.cardSize)
    #expect(abs(size.width - 85.6) < 0.5 && abs(size.height - 54) < 0.5)

    // Saved: the deck card is cropped, the batch shows the same image, and Undo brings both back.
    batch.commitCards()
    let cardID = batch.session.committedCardIDs[1]
    let uncropped = batch.session.items[1].front.current.cgImage
    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    await batch.crop(itemIDs[1], side: .front, to: rect, undoManager: undo)
    undo.endUndoGrouping()
    let card = try #require(deck.cards.first { $0.id == cardID })
    #expect(card.images[.front]?.current.pixelSize == CGSize(width: 1011, height: 638))
    #expect(batch.session.items[1].front.current.cgImage === card.images[.front]?.current.cgImage)
    #expect(batch.session.items[1].front.cardSize != nil)

    undo.undo()
    #expect(batch.session.items[1].front.current.cgImage === uncropped)
    #expect(deck.cards.first { $0.id == cardID }?.images[.front]?.current.cgImage === uncropped)
}

@MainActor
@Test func swappingAndRemovingBacksKeepsTheSavedCardsInStepAndUndoes() throws {
    let suite = "BatchCardEditTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let (batch, deck) = makeBatch(defaults: defaults)
    let side = tinySide
    let backA = try side(), backB = try side()
    batch.session.items = [
        BatchItem(front: try side(), back: backA), BatchItem(front: try side(), back: backB), BatchItem(front: try side())
    ]
    let itemIDs = batch.session.items.map(\.id)

    // While the backs are still to come the pairing is by order, so nothing changes.
    batch.session.phase = .backs
    batch.swapBacks(itemIDs[0], with: itemIDs[1], undoManager: nil)
    #expect(batch.session.items[0].back?.current.cgImage === backA.current.cgImage)

    batch.session.phase = .done
    batch.commitCards()
    func backs() -> [CGImage?] {
        batch.session.committedCardIDs.map { id in deck.cards.first { $0.id == id }?.images[.back]?.current.cgImage }
    }
    let undo = UndoManager()
    undo.groupsByEvent = false

    undo.beginUndoGrouping()
    batch.swapBacks(itemIDs[0], with: itemIDs[1], undoManager: undo)
    undo.endUndoGrouping()
    #expect(batch.session.items[0].back?.current.cgImage === backB.current.cgImage)
    #expect(batch.session.items[1].back?.current.cgImage === backA.current.cgImage)
    #expect(backs()[0] === backB.current.cgImage && backs()[1] === backA.current.cgImage)

    // The third card had no back: it takes card 1's, which is then front only on the page.
    undo.beginUndoGrouping()
    batch.swapBacks(itemIDs[0], with: itemIDs[2], undoManager: undo)
    undo.endUndoGrouping()
    #expect(batch.session.items[0].back == nil && backs()[0] == nil)
    #expect(deck.cards.first { $0.id == batch.session.committedCardIDs[0] }?.backless == true)
    #expect(backs()[2] === backB.current.cgImage)
    #expect(deck.cards.first { $0.id == batch.session.committedCardIDs[2] }?.backless == false)

    undo.beginUndoGrouping()
    batch.removeBack(itemIDs[1], undoManager: undo)
    undo.endUndoGrouping()
    #expect(batch.session.items[1].back == nil && backs()[1] == nil)

    undo.undo()
    undo.undo()
    undo.undo()
    #expect(batch.session.items[0].back?.current.cgImage === backA.current.cgImage)
    #expect(batch.session.items[1].back?.current.cgImage === backB.current.cgImage)
    #expect(batch.session.items[2].back == nil)
    #expect(backs()[0] === backA.current.cgImage && backs()[1] === backB.current.cgImage && backs()[2] == nil)
}

@MainActor
private func makeBatch(defaults: UserDefaults) -> (BatchController, CardDeck) {
    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let connection = ScannerConnection(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
    let export = ExportService(deck: deck, settings: settings, board: board, defaults: defaults)
    let batch = BatchController(
        scanner: scanner, connection: connection, settings: settings, deck: deck, board: board, export: export
    )
    return (batch, deck)
}

private func tinySide() throws -> SideImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
}

@MainActor
@Test func redactingASavedCardSkipsAChangedImageAndCannotBeReset() async throws {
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
    func side() throws -> SideImage {
        let context = try #require(CGContext(
            data: nil, width: 8, height: 8, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ))
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        return SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    }
    batch.session.items = [BatchItem(front: try side())]
    batch.session.phase = .done
    batch.commitCards()
    let itemID = batch.session.items[0].id
    let box = [CGRect(x: 0, y: 0, width: 4, height: 4)]

    // The classic interface changed the deck card: a box drawn on the batch image is not applied to it.
    let changed = try side()
    deck.cards[0].images[.front] = changed
    await batch.redact(itemID, side: .front, box, undoManager: nil)
    #expect(deck.cards[0].images[.front]?.current.cgImage === changed.current.cgImage)
    #expect(batch.session.items[0].front.current.cgImage === changed.current.cgImage)
    #expect(board.status == loc("This side was changed in the meantime. Draw on it again."))

    // On the image shown, the box is burned in, and Reset keeps it.
    batch.session.items[0].recognition[.front] = CardInfo()
    await batch.redact(itemID, side: .front, box, undoManager: nil)
    let redacted = try #require(deck.cards[0].images[.front])
    #expect(redacted.current.cgImage !== changed.current.cgImage)
    #expect(redacted.original.cgImage === redacted.current.cgImage)
    #expect(batch.session.items[0].front.current.cgImage === redacted.current.cgImage)
    #expect(batch.session.items[0].recognition[.front] == nil)
    #expect(batch.redactionsInFlight == 0)
}
