import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

/// A crop by hand along four corners starts from the uncropped scan, so an automatic crop that cut too much is undone.
@MainActor
@Test func cornerCropCutsTheUncroppedScanKeepsTheSavedCardInStepAndUndoes() async throws {
    let suite = "CornerCropTests.\(UUID().uuidString)"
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

    // A 2000 × 1400 pixel scan at 300 dpi whose automatic crop kept only an ID-1 sized corner of it.
    func side() throws -> SideImage {
        let context = try #require(CGContext(
            data: nil, width: 2000, height: 1400, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
        ))
        let original = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        let cut = try #require(original.cropped(to: CGRect(x: 0, y: 0, width: 1011, height: 638)))
        return SideImage(original: original, current: cut, cardSize: nil, thumbnail: cut.cgImage)
    }
    // A passport page, 125 × 88 mm: about 1476 × 1039 pixels at 300 dpi.
    let corners = [CGPoint(x: 100, y: 100), CGPoint(x: 1576, y: 100), CGPoint(x: 1576, y: 1139), CGPoint(x: 100, y: 1139)]

    batch.session.items = [BatchItem(front: try side())]
    batch.session.phase = .done
    batch.commitCards()
    let itemID = try #require(batch.session.items.first?.id)
    let cardID = try #require(batch.session.committedCardIDs.first)
    let before = batch.session.items[0].front.current.cgImage

    let undo = UndoManager()
    undo.groupsByEvent = false
    undo.beginUndoGrouping()
    await batch.crop(itemID, side: .front, corners: corners, undoManager: undo)
    undo.endUndoGrouping()

    let cropped = batch.session.items[0].front
    let size = try #require(cropped.cardSize)
    #expect(abs(size.width - 125) < 1 && abs(size.height - 88) < 1)
    #expect(cropped.corners == corners)
    #expect(deck.cards.first { $0.id == cardID }?.images[.front]?.current.cgImage === cropped.current.cgImage)

    undo.undo()
    #expect(batch.session.items[0].front.current.cgImage === before)
}
