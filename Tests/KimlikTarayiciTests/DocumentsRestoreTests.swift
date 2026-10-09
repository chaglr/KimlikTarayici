import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

@MainActor
@Test func restoreDeletedInsertsAtIndexAndSelectsIt() throws {
    let suite = "DocumentsRestoreTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let connection = ScannerConnection(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
    let documents = DocumentsController(scanner: scanner, connection: connection, settings: settings, board: board)

    let first = DocumentPage(image: try makeImage(), thumbnail: nil)
    let second = DocumentPage(image: try makeImage(), thumbnail: nil)
    let restored = DocumentPage(image: try makeImage(), thumbnail: nil)

    documents.restoreDeleted(first, at: 0)
    documents.restoreDeleted(second, at: 5)
    #expect(documents.pages.map(\.id) == [first.id, second.id])
    #expect(documents.selectedID == second.id)

    documents.restoreDeleted(restored, at: 0)
    #expect(documents.pages.map(\.id) == [restored.id, first.id, second.id])
    #expect(documents.selectedID == restored.id)
}

private func makeImage() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}
