import SwiftUI

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

/// "Scan Beam" design tokens: system backgrounds and label colours, plus one accent, phosphor teal, taken from
/// the app icon's scanner lamp. Every colour adapts to light and dark appearance; colours used for text keep a
/// contrast of at least 4.5:1 against the window background and `surface` in both appearances.
enum Theme {
    /// Phosphor teal: #4FA892 in dark appearance (matte, so buttons do not glare at night; 5.8:1 on the window
    /// background and 5.4:1 for the dark label on it), #0A6F58 in light (5.2:1 on the window background).
    static let accent = dynamic(light: 0x0A6F58, dark: 0x4FA892)
    /// Tint of the primary glass buttons: a deep teal, so white text on the translucent glass stays at 6:1 in
    /// dark appearance and the buttons read as glass rather than a bright solid fill.
    static let primaryGlass = dynamic(light: 0x0A6F58, dark: 0x1F6F5C)
    /// Label on the primary glass.
    static let onPrimaryGlass = dynamic(light: 0xFFFFFF, dark: 0xEDEFEE)
    /// Text and symbols placed on a solid `accent` fill.
    static let onAccent = dynamic(light: 0xFFFFFF, dark: 0x062A21)
    /// Tinted background of a selected or hovered element.
    static let accentFill = accent.opacity(0.14)
    /// The scanner lamp: brighter than `accent`, used only for the decorative beam line and its glow.
    static let beam = dynamic(light: 0x12B892, dark: 0x5CFFD6)

    /// Window canvas: the system window background (paper-white in light, graphite in dark).
    static let background = Color(platform: .windowBackground)
    /// Raised surfaces (tiles, panels): white paper in light, lifted graphite in dark.
    static let surface = Color(platform: .controlBackground)
    /// Hairline borders and dividers.
    static let separator = Color(platform: .separator)

    static let textPrimary = Color(platform: .label)
    static let textSecondary = Color(platform: .secondaryLabel)
    /// The system tertiary label colour is below 4.5:1 on `surface`, so this stays on the secondary one.
    static let textTertiary = Color(platform: .secondaryLabel)
    static let warning = dynamic(light: 0x8A5000, dark: 0xFFB340)

    static let cornerRadius: CGFloat = 14

    /// An asset-free colour that resolves per appearance (light/dark).
    private static func dynamic(light: UInt32, dark: UInt32) -> Color {
        #if canImport(AppKit)
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(rgb: isDark ? dark : light)
        })
        #else
        Color(uiColor: UIColor { traits in UIColor(rgb: traits.userInterfaceStyle == .dark ? dark : light) })
        #endif
    }
}

/// The system colours the tokens are built from, named once for both platforms.
private enum SystemColor {
    case windowBackground, controlBackground, separator, label, secondaryLabel
}

private extension Color {
    init(platform color: SystemColor) {
        #if canImport(AppKit)
        switch color {
        case .windowBackground: self.init(nsColor: .windowBackgroundColor)
        case .controlBackground: self.init(nsColor: .controlBackgroundColor)
        case .separator: self.init(nsColor: .separatorColor)
        case .label: self.init(nsColor: .labelColor)
        case .secondaryLabel: self.init(nsColor: .secondaryLabelColor)
        }
        #else
        switch color {
        case .windowBackground: self.init(uiColor: .systemBackground)
        case .controlBackground: self.init(uiColor: .secondarySystemBackground)
        case .separator: self.init(uiColor: .separator)
        case .label: self.init(uiColor: .label)
        case .secondaryLabel: self.init(uiColor: .secondaryLabel)
        }
        #endif
    }
}

#if canImport(AppKit)
private extension NSColor {
    convenience init(rgb: UInt32) {
        self.init(
            srgbRed: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
#else
private extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }
}
#endif

extension View {
    /// Standard section header: subheadline, semibold, secondary label colour.
    func sectionHeader() -> some View {
        font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textSecondary)
    }

    /// A raised surface with a hairline border.
    func themeSurface(cornerRadius: CGFloat = Theme.cornerRadius) -> some View {
        background(Theme.surface, in: .rect(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Theme.separator, lineWidth: 1))
    }

    /// Liquid Glass for floating controls; a solid surface with a hairline instead when Reduce Transparency
    /// is on.
    func themeGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(ThemeGlass(shape: shape))
    }
}

private struct ThemeGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    func body(content: Content) -> some View {
        if reduceTransparency {
            content
                .background(Theme.surface, in: shape)
                .overlay(shape.strokeBorder(Theme.separator, lineWidth: 1))
        } else {
            content.glassEffect(.regular, in: shape)
        }
    }
}
