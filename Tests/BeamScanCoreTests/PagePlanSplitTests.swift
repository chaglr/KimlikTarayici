import CoreGraphics
import Testing
@testable import BeamScanCore

// Behaviour: PagePlan.split does not trap when the item list is shorter than the planned cards, and a huge margin
// never gives a page a negative size. Module: BeamScanCore (PageLayout.swift). Existing tests: BeamScanCoreTests.swift.
// Instruction: "devam et".

@Test func splitToleratesFewerItemsThanPlanned() {
    let card = CGSize(width: 200, height: 290)
    let plan = PagePlan(cards: [[card], [card], [card]], arrangement: .stacked)
    // Three planned cards but one item: must return one entry per page without trapping.
    #expect(plan.split([["a"]]).count == plan.pages.count)
}
