import Foundation
import Testing
@testable import KimlikTarayici

// Behaviour: each type keeps its own warning (the Photos tab's notes showed under the empty ID Cards pane on the
// iPhone), Clear All forgets the kept ones, and photos at the edge get one sentence instead of one each.
// Module: KimlikTarayici, AppState.scanMode and PhotosController.edgeNote. Existing tests: none for these.
// Instruction: "Yes, fix all five" (the iPhone review).

@MainActor
@Test func eachTypeKeepsItsOwnWarning() {
    let state = AppState()
    state.scanMode = .photos
    state.board.warning = "Photo note"
    state.scanMode = .multi
    #expect(state.board.warning == nil)
    state.board.warning = "Card note"
    state.board.expiredDocuments = [Date(timeIntervalSince1970: 0)]
    state.scanMode = .documents
    #expect(state.board.warning == nil)
    state.scanMode = .photos
    #expect(state.board.warning == "Photo note")
    // Single and Batch are one type: switching between them keeps the warning.
    state.scanMode = .single
    #expect(state.board.warning == "Card note")
    #expect(state.board.expiredDocuments.count == 1)
    state.scanMode = .multi
    #expect(state.board.warning == "Card note")

    state.scanMode = .photos
    state.clearAll(undoManager: nil)
    #expect(state.tabWarnings.isEmpty)
    state.scanMode = .single
    #expect(state.board.warning == nil)
}

@MainActor
@Test func photosAtTheEdgeShareOneSentence() throws {
    #expect(PhotosController.edgeNote([]) == nil)
    let one = try #require(PhotosController.edgeNote([2]))
    let many = try #require(PhotosController.edgeNote([1, 3, 6]))
    #expect(one.contains("2"))
    #expect(many.contains("1") && many.contains("3") && many.contains("6"))
    #expect(many.components(separatedBy: "\n").count == 1)
}
