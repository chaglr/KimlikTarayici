import CoreGraphics
import Foundation
import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: saving one PDF per card never overwrites a file in the folder, and leaves no partial files behind.
// Module: KimlikTarayici, ExportService.exportSeparatePages. Existing tests: none for export.
// Instruction: "devam et".

@MainActor
@Test func separatePagesNeverOverwriteAndLeaveNoPartialFiles() async throws {
    let suite = "ExportServiceTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let folder = FileManager.default.temporaryDirectory.appending(path: "export-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }

    let board = StatusBoard()
    let settings = OutputSettings(defaults: defaults)
    let deck = CardDeck(board: board, settings: settings)
    let service = ExportService(deck: deck, settings: settings, board: board, defaults: defaults)
    let card = try cardWithFront(name: "Test Card")
    let existing = folder.appending(path: "Test-Card.pdf")
    try Data("keep".utf8).write(to: existing)

    let written = await service.exportSeparatePages([card, card], to: folder)

    #expect(written.map(\.lastPathComponent) == ["Test-Card_2.pdf", "Test-Card_3.pdf"])
    #expect(try Data(contentsOf: existing) == Data("keep".utf8))
    let names = try FileManager.default.contentsOfDirectory(atPath: folder.path())
    #expect(!names.contains { $0.hasSuffix(".part") })
}

private func cardWithFront(name: String) throws -> CardEntry {
    let context = try #require(CGContext(
        data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    var card = CardEntry(template: DocumentTemplate(name: name))
    card.images[.front] = SideImage(original: image, current: image, cardSize: nil, thumbnail: image.cgImage)
    return card
}
