import Foundation
import Testing
@testable import KimlikTarayici

@Test func arrowsMoveToTheNeighbourWithBothSidesAndStopAtTheEnds() {
    let ids = [UUID(), UUID(), UUID()]
    let middle = CardFocus(itemID: ids[1], side: .back)

    #expect(middle.moved(by: 1, in: ids) == CardFocus(itemID: ids[2]))
    #expect(middle.moved(by: -1, in: ids) == CardFocus(itemID: ids[0]))
    let last = CardFocus(itemID: ids[2], side: .front)
    #expect(last.moved(by: 1, in: ids) == last)
    #expect(CardFocus(itemID: UUID()).moved(by: 1, in: ids).itemID != ids[0])
}

@Test func backGoesFromOneSideToBothSidesToTheGrid() {
    let id = UUID()
    #expect(CardFocus(itemID: id, side: .front).back == CardFocus(itemID: id))
    #expect(CardFocus(itemID: id).back == nil)
}
