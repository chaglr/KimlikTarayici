import BeamScanCore
import SwiftUI

/// The measures of the glass interface. One 8 pt grid, one margin and one control height, so everything lines up and
/// mirrors about the vertical axis of the window. The controls themselves are the system's: the glass button styles,
/// the tabs picker, the toolbar, the inspector.
enum GlassMetrics {
    static let unit: CGFloat = 8
    static let margin: CGFloat = 24
    /// How far a grouped `Form` sets its sections in from its edges; a header above a form starts there too.
    #if os(macOS)
    static let formInset: CGFloat = 20
    #else
    static let formInset: CGFloat = 16
    #endif
    /// A touch screen gets Control Center sized controls, the Mac the compact ones.
    #if os(macOS)
    static let controlHeight: CGFloat = 36
    static let capsuleSegment: CGFloat = 64
    static let symbolFont = Font.body.weight(.semibold)
    static let scanSymbolFont = Font.title.weight(.semibold)
    /// The capsule's symbols drawn to a height (outline only, no side bearings), and the scan symbol a size up.
    static let symbolHeight: CGFloat = 17
    static let scanSymbolHeight: CGFloat = 24
    /// The resolution's emblem: about as wide and heavy as the symbols beside it in the capsule.
    static let dpiEmblem = CGSize(width: 24, height: 17)
    /// 11 pt, the smallest text macOS uses on controls (9.5 pt was hard to read); fits the 13 pt inside the frame.
    static let dpiEmblemFontSize: CGFloat = 11
    /// The clear space between the number and the emblem's line, the same on both sides.
    static let dpiEmblemInset: CGFloat = 4
    #else
    static let controlHeight: CGFloat = 56
    static let capsuleSegment: CGFloat = 88
    static let symbolFont = Font.title2.weight(.semibold)
    static let scanSymbolFont = Font.largeTitle.weight(.semibold)
    static let symbolHeight: CGFloat = 24
    static let scanSymbolHeight: CGFloat = 33
    // About as wide as the palette symbol, the same height as the small symbols.
    static let dpiEmblem = CGSize(width: 30, height: 24)
    static let dpiEmblemFontSize: CGFloat = 12.5
    static let dpiEmblemInset: CGFloat = 6
    #endif
    /// Shared header slot, as wide as the scanner outline at the shared symbol height.
    static let headerSymbolWidth: CGFloat = symbolHeight * 1.28

    /// The bottom bar's text buttons: on the Mac as tall as the scan capsule (36 pt), so the row has one height.
    #if os(macOS)
    static let stepControlSize = ControlSize.extraLarge
    #else
    static let stepControlSize = ControlSize.large
    #endif

    /// The square a round button's symbol sits in, so every circle has one diameter.
    #if os(macOS)
    static let iconSymbolBox: CGFloat = 16
    #else
    static let iconSymbolBox: CGFloat = 28
    #endif
    static var dpiEmblemFont: Font { .system(size: dpiEmblemFontSize, weight: .bold, design: .rounded) }
    /// Labels and chips that are not controls: one grid step under a control.
    static let chipHeight: CGFloat = 32
    /// The caption under a card: a small gap, then a band as high as its type chip with the number centred in it, so
    /// the number stands at the same height with or without the chip.
    static let captionChipHeight: CGFloat = chipHeight - unit
    static let captionHeight: CGFloat = unit / 2 + captionChipHeight
    /// The narrowest the bottom bar's one row goes: twice the left group, the widest step buttons, and the gaps; 32 pt
    /// more since the two step buttons grew from 176 to the capsule's 192 pt.
    static let bottomRowMinimum: CGFloat = 592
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

    /// An ID-1 card's standard corner (3.18 mm) scaled to a card drawn `width` points wide.
    static func cardRadius(width: CGFloat) -> CGFloat {
        width * CardGeometry.id1CornerRadius / CardGeometry.id1LongSide
    }
}

extension View {
    #if os(macOS)
    fileprivate static var iconControlSize: ControlSize { .large }
    #else
    fileprivate static var iconControlSize: ControlSize { .extraLarge }
    #endif

    /// A round system glass control for a symbol on its own; tinted while what it opens is open. Every circle is one
    /// diameter: sized to its own symbol, a wide one (`scanner`) made a larger circle than a narrow one beside it.
    @ViewBuilder
    /// `size`: the bottom bar passes `.extraLarge` so its circles are as tall as the capsule beside them.
    func glassIconButton(isOn: Bool = false, size: ControlSize? = nil) -> some View {
        Group {
            if isOn { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
        }
        .buttonBorderShape(.circle).controlSize(size ?? Self.iconControlSize).focusEffectDisabled()
        .labelStyle(GlassIconLabelStyle())
    }
}

/// A symbol on its own in one square, whatever the symbol's width, so every round button around it is the same size.
/// The title stays the label's name for VoiceOver.
struct GlassIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label {
            configuration.title
        } icon: {
            configuration.icon.frame(width: GlassMetrics.iconSymbolBox, height: GlassMetrics.iconSymbolBox)
        }
        .labelStyle(.iconOnly)
    }
}

/// The glass of the pane and the columns beside it: clear in dark mode, regular in light mode, where clear glass
/// vanishes on the light window and a white page with it.
private struct PaneGlass: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content.glassEffect(colorScheme == .dark ? .clear : .regular, in: .rect(cornerRadius: GlassMetrics.paneRadius))
    }
}

extension View {
    func paneGlass() -> some View { modifier(PaneGlass()) }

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
