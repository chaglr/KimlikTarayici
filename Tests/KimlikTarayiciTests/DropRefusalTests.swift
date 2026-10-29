import Foundation
import Testing
@testable import KimlikTarayici

// Behaviour: a refused drop says why; an accepted one says nothing.

@MainActor
@Test func dropRefusalExplainsBusyAndUnsupportedDrops() {
    let pdf = URL(fileURLWithPath: "/tmp/card.pdf")
    let text = URL(fileURLWithPath: "/tmp/notes.txt")
    #expect(AppState.dropRefusal([pdf, text], acceptsDrops: true) == nil)
    #expect(AppState.dropRefusal([pdf], acceptsDrops: false) != nil)
    #expect(AppState.dropRefusal([text], acceptsDrops: true) != nil)
}
