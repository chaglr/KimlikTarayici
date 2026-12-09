import Testing
@testable import KimlikTarayici

// VoiceOver steps the type wheel with swipe up/down; it moves one kind and stops at the ends.

@Test func typeSwitchStepsOneKindAndStopsAtTheEnds() {
    #expect(GlassTypeSwitch.mode(after: .single, by: 1) == .photos)
    #expect(GlassTypeSwitch.mode(after: .photos, by: 1) == .documents)
    #expect(GlassTypeSwitch.mode(after: .documents, by: 1) == .documents)
    #expect(GlassTypeSwitch.mode(after: .single, by: -1) == .single)
}

@Test func typeSwitchTreatsBatchAsIDCards() {
    #expect(GlassTypeSwitch.mode(after: .multi, by: 1) == .photos)
}
