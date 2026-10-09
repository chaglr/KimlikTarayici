import SwiftUI

extension EnvironmentValues {
    /// True inside a `HoverTileButtonStyle` label while the tile is hovered, pressed or selected, so labels
    /// can tint inner icons lime.
    @Entry var isTileHighlighted = false
}

/// Dark tile that lights up lime on hover, press or selection. Two variants:
/// `.tile` (surface, 1 px stroke; template and batch tiles) and `.rail` (no stroke; card-rail items).
///
/// Usage: `Button(action) { HStack { … } }.buttonStyle(HoverTileButtonStyle(isSelected: selected))`.
/// Inside the label read `@Environment(\.isTileHighlighted)` to tint secondary icons.
struct HoverTileButtonStyle: ButtonStyle {
    enum Variant: Sendable { case tile, rail }

    var isSelected = false
    var variant = Variant.tile
    var cornerRadius: CGFloat = 14
    var padding: CGFloat = 12

    func makeBody(configuration: Configuration) -> some View {
        HoverTileBody(
            configuration: configuration, isSelected: isSelected, variant: variant,
            cornerRadius: cornerRadius, padding: padding
        )
    }
}

private struct HoverTileBody: View {
    let configuration: ButtonStyleConfiguration
    let isSelected: Bool
    let variant: HoverTileButtonStyle.Variant
    let cornerRadius: CGFloat
    let padding: CGFloat
    @State private var isHovered = false
    @Environment(\.isEnabled) private var isEnabled

    private var highlighted: Bool { isHovered || configuration.isPressed || isSelected }

    var body: some View {
        switch variant {
        case .tile:
            configuration.label
                .foregroundStyle(highlighted ? Theme.accent : Theme.textPrimary)
                .environment(\.isTileHighlighted, highlighted)
                .padding(padding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(highlighted ? Theme.accentSoft : Theme.surface, in: .rect(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(highlighted ? Theme.accent.opacity(0.6) : Theme.surfaceStroke, lineWidth: 1)
                )
                .contentShape(.rect(cornerRadius: cornerRadius))
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.12), value: highlighted)
        case .rail:
            let hot = isHovered || configuration.isPressed
            configuration.label
                .foregroundStyle(isSelected ? Theme.accent : (hot ? Theme.textPrimary : Theme.textSecondary))
                .environment(\.isTileHighlighted, highlighted)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(isSelected ? Theme.accentSoft : (hot ? Theme.surface : .clear))
                )
                .contentShape(.rect(cornerRadius: cornerRadius))
                .opacity(isEnabled ? 1 : 0.4)
                .onHover { isHovered = $0 }
                .animation(.easeOut(duration: 0.15), value: highlighted)
        }
    }
}

extension ButtonStyle where Self == HoverTileButtonStyle {
    static var hoverTile: HoverTileButtonStyle { HoverTileButtonStyle() }
    static func hoverTile(selected: Bool) -> HoverTileButtonStyle { HoverTileButtonStyle(isSelected: selected) }
    /// Card-rail item look (radius 12, no stroke); the caller still sets its own width.
    static func railItem(selected: Bool) -> HoverTileButtonStyle {
        HoverTileButtonStyle(isSelected: selected, variant: .rail, cornerRadius: 12, padding: 0)
    }
}

/// Amber warning card: icon + message, optionally dismissable.
///
/// Usage: `if let warning { WarningBanner(text: warning) { state.warning = nil } }`
/// (omit the trailing closure for a non-dismissable banner).
struct WarningBanner: View {
    let text: String
    var onDismiss: (() -> Void)?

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
                    Label("Dismiss warning", systemImage: "xmark")
                        .labelStyle(.iconOnly)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.warning)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.warning.opacity(0.10), in: .rect(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.warning.opacity(0.35), lineWidth: 1))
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
