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

// The cut-off warning is measured per scanner: the HP's ~2 mm is not claimed for any other one.
@MainActor
@Test func edgeAdviceFollowsTheScannerProfile() throws {
    let hp = try #require(ScanController.edgeAdvice(touching: [.left], profile: .hpOfficeJet5200)) // swiftlint:disable:this identifier_name
    #expect(hp.advice.contains("2"))
    let unknown = try #require(ScanController.edgeAdvice(touching: [.left], profile: .default))
    #expect(unknown.advice != hp.advice)
    var seesItAll = ScannerProfile.default
    seesItAll.lostEdgeMillimetres = ["left": 0, "top": 0, "right": 0, "bottom": 0]
    #expect(ScanController.edgeAdvice(touching: [.left], profile: seesItAll) == nil)
    #expect(ScanController.edgeAdvice(touching: [], profile: .default) == nil)
}
