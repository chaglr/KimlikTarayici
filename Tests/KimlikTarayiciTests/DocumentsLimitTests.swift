import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: a documents session keeps at most DocumentsController.maxPages pages and says so when more arrive.
// Module: KimlikTarayici, DocumentsController. Existing tests: DocumentsRestoreTests.swift (its makeImage helper is private).
// Instruction: "devam et".

@MainActor
@Test func importKeepsOnlyTheFirstPagesUpToTheLimit() async throws {
    let suite = "DocumentsLimitTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }

    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let connection = ScannerConnection(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let scanner = ScanController(connection: connection, settings: settings, deck: deck, board: board)
    let documents = DocumentsController(scanner: scanner, connection: connection, settings: settings, board: board)

    let images = try (0..<(DocumentsController.maxPages + 5)).map { _ in try tinyImage() }
    try await documents.importImages(images)

    #expect(documents.pages.count == DocumentsController.maxPages)
    #expect(board.warning != nil)
}

private func tinyImage() throws -> ScanImage {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    return ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
}
