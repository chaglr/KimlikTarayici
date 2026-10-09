import SwiftUI

/// Mint's small round icon buttons in the top bar; `isActive` tints the icon lime.
/// Always pass a `Label(title, systemImage:)` (icon-only style hides the title visually but keeps it as the
/// accessibility label).
struct IconButtonStyle: ButtonStyle {
    var isActive = false

    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration, isActive: isActive)
    }
}

private struct IconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let isActive: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var isHovered = false

    var body: some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 14, weight: .regular))
            .foregroundStyle(isActive ? Theme.accent : Theme.textPrimary.opacity(0.85))
            .frame(width: 32, height: 32)
            .background(isHovered || configuration.isPressed ? Theme.surface : .clear, in: .circle)
            .overlay(Circle().strokeBorder(isHovered ? Theme.surfaceStroke : .clear, lineWidth: 1))
            .contentShape(.circle)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.3)
            .onHover { isHovered = $0 }
    }
}

extension ButtonStyle where Self == IconButtonStyle {
    static var themeIcon: IconButtonStyle { IconButtonStyle() }
    static func themeIcon(active: Bool) -> IconButtonStyle { IconButtonStyle(isActive: active) }
}

extension View {
    /// Thin outline capsule around small top-bar controls (status, scanner menu).
    func themeOutlineCapsule(_ stroke: Color = Color.white.opacity(0.3)) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay(Capsule().strokeBorder(stroke, lineWidth: 1))
            .contentShape(.capsule)
    }

    /// Dark rounded field for text input on Mint surfaces.
    func themeField() -> some View {
        textFieldStyle(.plain)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .themeSurface(cornerRadius: 10)
    }
}

/// Capsule segmented control with a lime selection. Behaves like a picker for VoiceOver: a container whose
/// segments are buttons carrying the selected trait; segments are keyboard focusable.
struct ThemeSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [Value]
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button {
                    selection = option
                } label: {
                    Text(title(option))
                        .font(.system(size: 12, weight: .medium))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .foregroundStyle(selected ? Color.black : Theme.textSecondary)
                        .background(selected ? Theme.accent : .clear, in: .capsule)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(title(option))
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
        .accessibilityElement(children: .contain)
        .padding(3)
        .background(Theme.surface, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.surfaceStroke, lineWidth: 1))
    }
}

/// Big ultra-light number with a spaced caption underneath, as in Mint's bottom stats.
struct StatColumn: View {
    let value: String
    let caption: String
    var size: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(Theme.display(size))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
                .contentTransition(.numericText())
            Text(caption).themeLabel()
        }
    }
}
