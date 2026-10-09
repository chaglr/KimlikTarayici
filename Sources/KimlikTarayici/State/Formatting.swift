import CoreGraphics
import Foundation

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
