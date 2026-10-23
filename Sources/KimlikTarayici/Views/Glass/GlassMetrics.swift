import SwiftUI

/// The measures of the glass interface. One 8 pt grid, one margin and one control height, so everything lines up and
/// mirrors about the vertical axis of the window. The controls themselves are the system's: the glass button styles,
/// the tabs picker, the toolbar, the inspector.
enum GlassMetrics {
    static let unit: CGFloat = 8
    static let margin: CGFloat = 24
    static let controlHeight: CGFloat = 36
    /// Labels and chips that are not controls: one grid step under a control.
    static let chipHeight: CGFloat = 32
    /// The narrowest the bottom bar's one row goes: twice the left group, the widest step buttons, and the gaps
    /// (2 x 144 + 176 + 2 x 24).
    static let bottomRowMinimum: CGFloat = 560
    static let paneRadius: CGFloat = 24
    static let tileRadius: CGFloat = 12
    /// Width over height of an ID-1 card.
    static let cardRatio: CGFloat = 85.6 / 53.98
}

extension View {
    /// A round system glass control for a symbol on its own; tinted while what it opens is open.
    @ViewBuilder
    func glassIconButton(isOn: Bool = false) -> some View {
        if isOn {
            buttonStyle(.glassProminent).buttonBorderShape(.circle).controlSize(.large).focusEffectDisabled()
        } else {
            buttonStyle(.glass).buttonBorderShape(.circle).controlSize(.large).focusEffectDisabled()
        }
    }
}

extension View {
    /// Escape closes a floating column on the Mac; a touch screen closes it by dragging the sheet down.
    @ViewBuilder
    func closesOnEscape(_ close: @escaping () -> Void) -> some View {
        #if os(macOS)
        onExitCommand { withAnimation { close() } }
        #else
        self
        #endif
    }
}
