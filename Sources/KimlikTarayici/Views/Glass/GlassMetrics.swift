import SwiftUI

/// The measures of the glass interface. One 8 pt grid, one margin and one control height, so everything lines up and
/// mirrors about the vertical axis of the window. The controls themselves are the system's: the glass button styles,
/// the tabs picker, the toolbar, the inspector.
enum GlassMetrics {
    static let unit: CGFloat = 8
    static let margin: CGFloat = 24
    /// A touch screen gets Control Center sized controls, the Mac the compact ones.
    #if os(macOS)
    static let controlHeight: CGFloat = 36
    static let capsuleSegment: CGFloat = 64
    static let symbolFont = Font.body.weight(.semibold)
    static let scanSymbolFont = Font.title.weight(.semibold)
    #else
    static let controlHeight: CGFloat = 56
    static let capsuleSegment: CGFloat = 88
    static let symbolFont = Font.title2.weight(.semibold)
    static let scanSymbolFont = Font.largeTitle.weight(.semibold)
    #endif
    /// Labels and chips that are not controls: one grid step under a control.
    static let chipHeight: CGFloat = 32
    /// The narrowest the bottom bar's one row goes: twice the left group, the widest step buttons, and the gaps
    /// (2 x 144 + 176 + 2 x 24).
    static let bottomRowMinimum: CGFloat = 560
    /// The largest a grid tile grows, so a few cards or pages do not fill a wide window.
    static let gridTileMaximum: CGFloat = 260
    /// The largest a card side grows in the card focus.
    static let focusTileMaximum: CGFloat = 1200
    /// The widest a centred status line runs before it wraps.
    static let statusTextWidth: CGFloat = 380
    /// The widest a centred warning runs before it wraps.
    static let warningTextWidth: CGFloat = 480
    static let paneRadius: CGFloat = 24
    static let tileRadius: CGFloat = 12
    /// Width over height of an ID-1 card.
    static let cardRatio: CGFloat = 85.6 / 53.98
    /// Width over height of an A4 page, portrait.
    static let pageRatio: CGFloat = 210 / 297
}

extension View {
    #if os(macOS)
    fileprivate static var iconControlSize: ControlSize { .large }
    #else
    fileprivate static var iconControlSize: ControlSize { .extraLarge }
    #endif

    /// A round system glass control for a symbol on its own; tinted while what it opens is open.
    @ViewBuilder
    func glassIconButton(isOn: Bool = false) -> some View {
        if isOn {
            buttonStyle(.glassProminent).buttonBorderShape(.circle).controlSize(Self.iconControlSize).focusEffectDisabled()
        } else {
            buttonStyle(.glass).buttonBorderShape(.circle).controlSize(Self.iconControlSize).focusEffectDisabled()
        }
    }
}

extension View {
    /// Escape closes a floating column on the Mac and, with a hardware keyboard, on iPhone and iPad; a touch screen
    /// also closes it by dragging the sheet down.
    @ViewBuilder
    func closesOnEscape(_ close: @escaping () -> Void) -> some View {
        #if os(macOS)
        onExitCommand { withAnimation { close() } }
        #else
        // A hardware keyboard's Escape on iPhone and iPad; it only reaches a view that has keyboard focus (see
        // `takesKeysOnAppear`).
        onKeyPress(.escape) { withAnimation { close() }; return .handled }
        #endif
    }

    /// Gives a floating column keyboard focus when it appears, so its `closesOnEscape` hears Escape. On the Mac the
    /// exit command needs no focus of its own.
    @ViewBuilder
    func takesKeysOnAppear() -> some View {
        #if os(macOS)
        self
        #else
        modifier(TakesKeysOnAppear())
        #endif
    }
}

#if !os(macOS)
private struct TakesKeysOnAppear: ViewModifier {
    @FocusState private var hasKeys: Bool

    func body(content: Content) -> some View {
        content.focusable().focusEffectDisabled().focused($hasKeys).onAppear { hasKeys = true }
    }
}
#endif
