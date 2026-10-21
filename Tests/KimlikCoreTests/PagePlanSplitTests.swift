import CoreGraphics
import Testing
@testable import KimlikCore

// Behaviour: PagePlan.split does not trap when the item list is shorter than the planned cards, and a huge margin
// never gives a page a negative size. Module: KimlikCore (PageLayout.swift). Existing tests: KimlikCoreTests.swift.
// Instruction: "devam et".

@Test func splitToleratesFewerItemsThanPlanned() {
    let card = CGSize(width: 200, height: 290)
    let plan = PagePlan(cards: [[card], [card], [card]], arrangement: .stacked, sizeMode: .actual, overflow: .newPage)
    // Three planned cards but one item: must return one entry per page without trapping.
    #expect(plan.split([["a"]]).count == plan.pages.count)
}
