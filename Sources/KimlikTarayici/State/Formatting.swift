import CoreGraphics
import Foundation

extension String {
    /// A measure never splits across lines: "3–5 mm" wrapped as "3–5" / "mm", and then as "3–" / "5 mm", in a narrow
    /// window. The unit takes a no-break space, and a range's dash a word joiner on each side.
    var keepingUnitsWithNumbers: String {
        replacing(/(\d)–(\d)/) { "\($0.1)\u{2060}–\u{2060}\($0.2)" }
            .replacing(/(\d) (mm|cm)\b/) { "\($0.1)\u{00A0}\($0.2)" }
    }
}

extension Double {
    /// "85,6 mm" in the user's locale.
    var millimetresText: String {
        Measurement(value: self, unit: UnitLength.millimeters)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided, numberFormatStyle: .number.precision(.fractionLength(1))))
    }

    /// "1,5°" in the user's locale; `fractionLength` digits after the separator.
    func degreesText(fractionLength: Int = 1) -> String {
        Measurement(value: self, unit: UnitAngle.degrees)
            .formatted(.measurement(width: .narrow, numberFormatStyle: .number.precision(.fractionLength(fractionLength))))
    }
}

extension CGSize {
    /// "85,6 mm × 54,0 mm" for a size in millimetres.
    var millimetresText: String {
        "\(Double(width).millimetresText) × \(Double(height).millimetresText)"
    }
}
