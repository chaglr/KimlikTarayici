import Testing
@testable import KimlikTarayici

// A narrow window wrapped "3–5 mm" as "3–5" / "mm"; the number and its unit are now joined by a no-break space.

@Test func numbersKeepTheirLengthUnit() {
    let text = "Keep them 1 cm apart and 3–5 mm in from the edges."
    #expect(text.keepingUnitsWithNumbers == "Keep them 1\u{00A0}cm apart and 3\u{2060}–\u{2060}5\u{00A0}mm in from the edges.")
}

@Test func wordsThatStartLikeAUnitStayAlone() {
    #expect("2 mmol and 3 cmd".keepingUnitsWithNumbers == "2 mmol and 3 cmd")
}
