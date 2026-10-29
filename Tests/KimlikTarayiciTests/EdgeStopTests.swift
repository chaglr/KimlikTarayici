import KimlikCore
import Testing
@testable import KimlikTarayici

// Behaviour: a batch pass stops after its preview when a card touches the edge of the glass; pressing again
// with the cards unmoved scans anyway.
// Module: KimlikTarayici, BatchController.stopsAtEdges. Existing tests: none.
// Instruction: "1 ve 2" (fill a cut-off edge, and warn before the full scan).

@MainActor
@Test func passStopsOnceForCardsAtTheEdge() {
    let atEdge: [[AutoCrop.Edge]] = [[], [.left]]
    #expect(!BatchController.stopsAtEdges([[], []], after: nil))
    #expect(BatchController.stopsAtEdges(atEdge, after: nil))
    #expect(!BatchController.stopsAtEdges(atEdge, after: atEdge))
    // A different card, or another edge, is a new case and stops again.
    #expect(BatchController.stopsAtEdges([[.left], []], after: atEdge))
    #expect(BatchController.stopsAtEdges([[], [.left, .top]], after: atEdge))
}
