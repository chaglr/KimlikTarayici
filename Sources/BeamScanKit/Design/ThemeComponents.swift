import SwiftUI

extension EnvironmentValues {
    /// True inside a `HoverTileButtonStyle` label while the tile is hovered, pressed or selected, so labels
    /// can tint inner icons with the accent.
    @Entry var isTileHighlighted = false
}

/// Surface tile that takes the accent tint on hover, press or selection (template and batch choice tiles).
///
/// Usage: `Button(action) { HStack { … } }.buttonStyle(HoverTileButtonStyle(isSelected: selected))`.
/// Inside the label read `@Environment(\.isTileHighlighted)` to tint secondary icons.
struct HoverTileButtonStyle: ButtonStyle {
    var isSelected = false
    var cornerRadius: CGFloat = 12
    var padding: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        HoverTileBody(configuration: configuration, isSelected: isSelected, cornerRadius: cornerRadius, padding: padding)
    }
}

private struct HoverTileBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let cornerRadius: CGFloat
    let padding: CGFloat
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    // A disabled tile never takes the hover or press tint.
    private var highlighted: Bool { (isEnabled && (isHovered || configuration.isPressed)) || isSelected }

    var body: some View {
        configuration.label
            .foregroundStyle(Theme.textPrimary)
            .environment(\.isTileHighlighted, highlighted)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: cornerRadius).fill(Theme.surface)
                    .overlay(RoundedRectangle(cornerRadius: cornerRadius).fill(highlighted ? Theme.accentFill : .clear))
            }
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(highlighted ? Theme.accent : Theme.separator, lineWidth: 1)
            )
            .contentShape(.rect(cornerRadius: cornerRadius))
            .opacity(isEnabled ? 1 : 0.4)
            .onHover { isHovered = $0 }
            .animation(.easeOut(duration: 0.12), value: highlighted)
    }
}

extension ButtonStyle where Self == HoverTileButtonStyle {
    static var hoverTile: HoverTileButtonStyle { HoverTileButtonStyle() }
    static func hoverTile(selected: Bool) -> HoverTileButtonStyle { HoverTileButtonStyle(isSelected: selected) }
}

/// Warning card in the warning colour: icon + message, optionally dismissable.
///
/// Usage: `if let warning { WarningBanner(text: warning) { state.warning = nil } }`
/// (omit the trailing closure for a non-dismissable banner).
struct WarningBanner: View {
    let text: String
    var onDismiss: (() -> Void)?
    /// Click target of the dismiss button in points (HIG: at least 28 on macOS).
    private static let dismissTarget: CGFloat = 28

    init(text: String, onDismiss: (() -> Void)? = nil) {
        self.text = text
        self.onDismiss = onDismiss
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.callout.weight(.medium))
                .foregroundStyle(Theme.warning)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let onDismiss {
                Button(action: onDismiss) {
                    Label("Dismiss warning", systemImage: "xmark.circle.fill")
                        .labelStyle(.iconOnly)
                        .font(.title3)
                        .foregroundStyle(Theme.warning)
                        .frame(minWidth: Self.dismissTarget, minHeight: Self.dismissTarget)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dismiss warning")
                .help("Dismiss warning")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.warning.opacity(0.10), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
        .accessibilityElement(children: .contain)
    }
}

/// Secondary-colour status caption under a workspace (two lines max).
///
/// Usage: `StatusLine(text: state.status)`.
struct StatusLine: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(Theme.textSecondary)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
    }
}
