import SwiftUI

/// Design tokens modelled on Mint: pure black canvas, a single lime accent, thin large numerals,
/// spaced small caps for labels and white outline pill buttons.
enum Theme {
    /// Lime accent (#C6F432).
    static let accent = Color(red: 0.776, green: 0.957, blue: 0.196)
    static let accentSoft = accent.opacity(0.18)
    static let background = Color(red: 0.02, green: 0.02, blue: 0.02)
    /// Raised surfaces (tiles, panels) barely lifted from the black canvas.
    static let surface = Color.white.opacity(0.045)
    static let surfaceStroke = Color.white.opacity(0.09)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.62)
    /// At least 4.5:1 on the black canvas, so it is safe for small body text.
    static let textTertiary = Color.white.opacity(0.52)
    static let warning = Color(red: 1.0, green: 0.72, blue: 0.25)

    static let cornerRadius: CGFloat = 18

    /// Huge, thin numerals as in Mint's "155,35 GB".
    static func display(_ size: CGFloat = 56) -> Font { .system(size: size, weight: .ultraLight, design: .default) }
    /// Small spaced capitals ("AVAILABLE").
    static let caption = Font.system(size: 11, weight: .medium).width(.expanded)
}

extension View {
    /// Small spaced capitals in the secondary colour, Mint's label style.
    func themeLabel() -> some View {
        font(Theme.caption).tracking(1.2).textCase(.uppercase).foregroundStyle(Theme.textSecondary)
    }

    /// A barely lifted dark surface with a hairline border.
    func themeSurface(cornerRadius: CGFloat = Theme.cornerRadius) -> some View {
        background(Theme.surface, in: .rect(cornerRadius: cornerRadius))
            .overlay(RoundedRectangle(cornerRadius: cornerRadius).strokeBorder(Theme.surfaceStroke, lineWidth: 1))
    }
}

/// Mint's white outline pill ("Review space →"); `prominent` fills it with the lime accent.
struct PillButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 13, weight: .semibold))
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .foregroundStyle(prominent ? Color.black : Theme.textPrimary)
            .background(prominent ? Theme.accent : .clear, in: .capsule)
            .overlay(Capsule().strokeBorder(prominent ? .clear : Theme.textPrimary.opacity(0.85), lineWidth: 1.2))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.35)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle() }
    static var pillProminent: PillButtonStyle { PillButtonStyle(prominent: true) }
}
