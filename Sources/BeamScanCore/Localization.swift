import CoreGraphics
import Foundation

/// Looks up user-visible text in the app bundle's `Localizable.strings` / `.stringsdict`
/// (`Resources/<lang>.lproj`). Keys are the Turkish source text; interpolated `String`s become `%@`
/// and integers `%lld`. Without a translation (or in tests) the Turkish key itself is returned.
public func loc(_ key: String.LocalizationValue) -> String {
    String(localized: key, bundle: .main)
}

public extension Double {
    /// Locale-aware number with one decimal ("85,6" in Turkish and German, "85.6" in English).
    var oneDecimal: String { formatted(.number.precision(.fractionLength(1))) }
}

public extension CGFloat {
    /// Locale-aware number with one decimal, see `Double.oneDecimal`.
    var oneDecimal: String { Double(self).oneDecimal }
}
