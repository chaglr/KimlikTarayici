import Testing
@testable import KimlikTarayici

// The dpi wheel showed half-cut values at its ends; past the centred value's neighbours it is now clear.

@Test func dpiWheelIsClearPastTheNeighbours() {
    // 192 pt capsule, 48 pt cells: neighbours end 24 pt from each edge, solid 12 pt further in.
    let fade = GlassWheelStep.fade(width: 192, cell: 48)
    #expect(fade.clear * 192 == 24)
    #expect(fade.solid * 192 == 36)
}

@Test func typeWheelKeepsWholeNeighbours() {
    // 120 pt, 40 pt cells: the neighbours reach the edges, so only a short fade over their outer quarter.
    let fade = GlassWheelStep.fade(width: 120, cell: 40)
    #expect(fade.clear == 0)
    #expect(fade.solid * 120 == 10)
}
