import BeamScanCore
import SwiftUI

/// The frame all three types share: a glass pane, the buttons of the step under it on the window's axis, and one row of
/// information under those. What differs between ID Cards, Photos and Documents is only what goes in the pane and on
/// the buttons. Everything in it is a system control.
struct GlassScaffold<Pane: View, Buttons: View>: View {
    var showsBeam = true
    @ViewBuilder let pane: Pane
    @ViewBuilder let buttons: Buttons
    @Environment(AppState.self) private var state
    @Environment(\.kindIsLeaving) private var isLeaving

    var body: some View {
        pane
            .opacity(isLeaving ? 0 : 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay { if showsBeam { GlassBeam() } }
            // Scrolled content runs on into the safe area (under the toolbar and bottom bar): keep it in the pane.
            .clipShape(.rect(cornerRadius: GlassMetrics.paneRadius))
            .paneGlass()
            // Over the pane, not in the bottom bar, so the buttons never move for it.
            .overlay(alignment: .top) { GlassNotice() }
            .modifier(GlassColumns())
            .padding(.horizontal, GlassMetrics.margin)
            // The system's bottom bar: the step's buttons and the information, in one row.
            .safeAreaBar(edge: .bottom) { GlassBottomBar { buttons } }
    }
}

/// The result of a save, a print or a cancel as a short-lived capsule at the top of the pane, like the "3 cards found."
/// chip. It leaves after a few seconds, or as soon as the next step sets a status of its own.
private struct GlassNotice: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let board = state.board
        ZStack {
            if let text = board.notice {
                Text(verbatim: text)
                    .font(.callout)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, GlassMetrics.unit * 2)
                    .frame(minHeight: GlassMetrics.chipHeight)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, GlassMetrics.unit * 2)
                    .padding(.horizontal, GlassMetrics.margin)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .smooth, value: board.notice)
        .task(id: board.notice) {
            guard let text = board.notice else { return }
            AccessibilityNotification.Announcement(text).post()
            guard (try? await Task.sleep(for: .seconds(4))) != nil, board.notice == text else { return }
            board.notice = nil
        }
    }
}

/// The one row under the pane, in the system's bottom bar. The step's buttons sit exactly on the window's axis; the
/// connection and the colour and resolution take an equal third on the left, Apple Intelligence an equal third on the
/// right, each against its edge of the pane, so the row spans the page and mirrors. A narrow window puts the three small controls on a
/// second row.
private struct GlassBottomBar<Buttons: View>: View {
    @ViewBuilder let buttons: Buttons
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: GlassMetrics.unit * 2) {
            warning
            ViewThatFits(in: .horizontal) {
                HStack(spacing: GlassMetrics.margin) {
                    HStack(spacing: GlassMetrics.unit) { GlassStatusButton(); GlassImportButton() }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    steps
                    GlassIntelligenceButton().frame(maxWidth: .infinity, alignment: .trailing)
                }
                // Equal thirds need room: below this width the row would lean to one side, so it wraps instead.
                .frame(minWidth: GlassMetrics.bottomRowMinimum)
                narrowRow(steps)
                // A step button beside the scan capsule is wider than an iPhone: the two stack, the main one below.
                narrowRow(steps(stacked: true))
            }
        }
        .controlSize(GlassMetrics.stepControlSize)
        // The first button would otherwise start with the keyboard focus ring around it.
        .focusEffectDisabled()
        .padding(.horizontal, GlassMetrics.margin)
        .padding(.vertical, GlassMetrics.unit * 2)
        .onChange(of: state.board.warning) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private var steps: some View { steps(stacked: false) }

    private func narrowRow(_ steps: some View) -> some View {
        VStack(spacing: GlassMetrics.unit * 2) {
            steps
            HStack(spacing: GlassMetrics.margin) {
                GlassStatusButton()
                GlassImportButton()
                GlassIntelligenceButton()
            }
        }
    }

    private func steps(stacked: Bool) -> some View {
        GlassEffectContainer(spacing: GlassMetrics.unit) {
            let layout = stacked ? AnyLayout(VStackLayout(spacing: GlassMetrics.unit))
                : AnyLayout(HStackLayout(spacing: GlassMetrics.unit))
            layout { buttons }
        }
        // One height for every step, so the bar and the pane above it do not jump between steps.
        .frame(minHeight: stacked ? nil : GlassMetrics.controlHeight)
        // See GlassCardFocus: the step's buttons change without an animation inside their glass container.
        .transaction { $0.animation = nil }
    }

    @ViewBuilder
    private var warning: some View {
        if let text = state.board.warning {
            Text(text)
                .font(.callout)
                .foregroundStyle(.orange)
                .multilineTextAlignment(.center)
                .frame(maxWidth: GlassMetrics.warningTextWidth)
        }
    }
}

extension View {
    /// The system glass button style: tinted for the one main action of a step, plain glass for the rest.
    @ViewBuilder
    func glassStyle(prominent: Bool) -> some View {
        if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass) }
    }
}

/// A button of a step. Every one is the same width, so the one or two of a step mirror about the axis. With
/// `startOver` it is a split button whose menu discards the scan in progress, so a step keeps its two buttons; the
/// menu also offers "Clear All…".
struct GlassStepButton: View {
    @Environment(AppState.self) private var state
    let title: String
    var isPrimary = false
    var isEnabled = true
    var startOver: (() -> Void)?
    /// Makes it a split button whose menu offers "Clear All…" even without `startOver`.
    var offersClearAll = false
    /// One more way to do the step, in the button's context menu (Save PDF's "Save PDF…" once it saves in one click).
    /// Not a menu button: a button with a menu loses the prominent tint.
    var menuItem: (title: String, action: () -> Void)?
    /// The tooltip when the title alone does not say what a click does.
    var help: String?
    let action: () -> Void

    /// Every step button's width: two fit a 402 pt iPhone; on the Mac the scan capsule's, so the two mirror on the axis.
    #if os(macOS)
    static let width: CGFloat = GlassStepSplitButton.width
    #else
    static let width: CGFloat = 168
    #endif
    /// A long title (German "Seite vom Glas scannen") does not fit 168 pt even scaled down, so the iPhone wraps it.
    #if os(macOS)
    static let lines = 1
    #else
    static let lines = 2
    #endif

    var body: some View {
        Group {
            if startOver != nil || offersClearAll {
                Menu {
                    if let startOver { Button(loc("New Scan"), action: startOver) }
                    Button(loc("Clear All…")) { state.confirmsClearAll = true }
                        .disabled(!state.canClearAll)
                } label: {
                    label
                } primaryAction: {
                    action()
                }
                // Without it the menu draws its own bezel and the prominent glass never reaches it.
                .menuStyle(.button)
            } else if let menuItem {
                Button(action: action) { label }
                    .contextMenu { Button(menuItem.title, action: menuItem.action) }
            } else {
                Button(action: action) { label }
            }
        }
        .controlSize(GlassMetrics.stepControlSize)
        .glassStyle(prominent: isPrimary)
        // A menu sizes itself to its title unless told to fill the width it gets.
        .buttonSizing(.flexible)
        .frame(width: Self.width)
        .disabled(!isEnabled)
        .help(Text(verbatim: help ?? title))
    }

    private var label: some View {
        Self.label(title)
    }

    /// Try a single shrinking line before allowing a long title to wrap.
    static func label(_ title: String) -> some View {
        ViewThatFits(in: .horizontal) {
            GlassShrinkingLineLayout {
                Text(verbatim: title).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            Text(verbatim: title).lineLimit(lines).minimumScaleFactor(0.7)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
    }
}

/// ViewThatFits tests the width at the smallest permitted font, then offers the line its actual available width.
private struct GlassShrinkingLineLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews[0].sizeThatFits(.unspecified)
        return CGSize(width: proposal.width ?? ideal.width * 0.7, height: ideal.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: .init(bounds.size))
    }
}

/// What a scan starts from, as one group like the type tabs above: colour, scan in the middle, resolution. One system
/// control group, so the three share a single glass capsule and the same width; the names are tooltips.
struct GlassStepSplitButton: View {
    let title: String
    var isPrimary = true
    var isEnabled = true
    let scan: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The resolution emblem was pressed: the capsule shows every resolution in its place until one is chosen.
    @State private var choosesResolution = false

    var body: some View {
        Group {
            if choosesResolution {
                // Fades, never blurs (rule 1): one frame of blurred symbols showed as the wheel opened.
                GlassResolutionChooser(isOpen: $choosesResolution).transition(.opacity)
            } else {
                // Each symbol centred in its third, so the scan symbol sits on the window's axis; equal gaps put it
                // 6 pt left of it, as the resolution emblem is wider than the colour symbol (owner checked the axes).
                HStack(spacing: 0) {
                    GlassColorToggle().frame(maxWidth: .infinity)
                    Button(action: scan) { Self.tapArea(Self.symbol("doc.viewfinder", height: GlassMetrics.scanSymbolHeight)) }
                        .foregroundStyle(isPrimary ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)) // the step's one main action
                        .disabled(!isEnabled)
                        .help(Text(verbatim: title))
                        .accessibilityLabel(Text(verbatim: title))
                        .frame(maxWidth: .infinity)
                    GlassResolutionButton { choosesResolution = true }.frame(maxWidth: .infinity)
                }
                .transition(.opacity)
            }
        }
        // Plain: `.borderless` added its own inset on the iPhone, so the gaps between the symbols outgrew the ends.
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .frame(width: Self.width, height: GlassMetrics.controlHeight)
        // Not `.interactive()`: its press glow lit the middle of the empty capsule while the wheel faded in (step 2).
        .glassEffect(.regular, in: .capsule)
        .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: choosesResolution)
    }

    /// The capsule's width, as wide as three of the old equal segments so nothing around it moves.
    static let width = GlassMetrics.capsuleSegment * 3
    /// The tap area each symbol gets on either side: 8 pt, so even the narrowest symbol is 44 pt wide on the iPhone.
    static let pad = GlassMetrics.unit

    /// A symbol drawn to `height`, its frame its own outline: a symbol at a font size carries side bearings (wider on the
    /// large scan symbol), which made equal spacers look unequal.
    static func symbol(_ name: String, height: CGFloat) -> some View {
        Image(systemName: name).resizable().scaledToFit().fontWeight(.semibold).frame(height: height)
    }

    /// A symbol with `pad` on each side and the capsule's full height as its tap area.
    static func tapArea(_ symbol: some View) -> some View {
        symbol.padding(.horizontal, pad).frame(maxHeight: .infinity).contentShape(Rectangle())
    }
}

/// Reading from a file instead of the scanner: a round control next to the scanner's status.
private struct GlassImportButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.export.requestFiles() } label: {
            GlassStepSplitButton.symbol("square.and.arrow.down", height: GlassMetrics.symbolHeight).foregroundStyle(.primary)
                .frame(width: GlassMetrics.iconSymbolBox, height: GlassMetrics.iconSymbolBox)
        }
            .glassIconButton(size: .extraLarge)
            .disabled(state.scanner.isScanning || state.isImporting)
            .help(Text("From File"))
            .accessibilityLabel(Text("From File"))
    }
}

/// A step button that opens a menu: the same width as `GlassStepButton`.
struct GlassStepMenu<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    var body: some View {
        Menu {
            content
        } label: {
            GlassStepButton.label(title)
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .controlSize(GlassMetrics.stepControlSize)
        .glassStyle(prominent: false)
        .buttonSizing(.flexible)
        .frame(width: GlassStepButton.width)
        .help(Text(verbatim: title))
    }
}

/// The scanner's connection as one round control, coloured by its state; it opens the scanner column.
private struct GlassStatusButton: View {
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    var body: some View {
        let connection = state.connection
        Button { withAnimation { panels.showsScanner.toggle() } } label: {
            let health = connection.printer.health
            Image(systemName: symbol(health)).font(GlassMetrics.symbolFont).foregroundStyle(health.color)
                .frame(width: GlassMetrics.iconSymbolBox, height: GlassMetrics.iconSymbolBox)
        }
        .glassIconButton(isOn: panels.showsScanner, size: .extraLarge)
        .help(loc("Scanner network status: \(connection.printer.health.title)"))
        .accessibilityLabel(Text(verbatim: connection.scannerName))
        .accessibilityValue(Text(verbatim: connection.printer.health.title))
    }

    /// With Differentiate Without Color the shape says what the colour says; SF Symbols has no scanner variants.
    private func symbol(_ health: PrinterMonitor.Health) -> String {
        guard differentiateWithoutColor else { return "scanner" }
        switch health {
        case .unreachable: return "wifi.slash"
        case .problem, .untrusted, .identityChanged: return "exclamationmark.triangle"
        case .searching, .ready, .busy: return "scanner"
        }
    }
}

/// Apple Intelligence as a round control with the system's symbol in the colours of Apple Intelligence; it opens the column on the right.
private struct GlassIntelligenceButton: View {
    @Environment(GlassPanels.self) private var panels

    var body: some View {
        Button { withAnimation { panels.showsIntelligence.toggle() } } label: {
            Image(systemName: "apple.intelligence").font(GlassMetrics.symbolFont).foregroundStyle(
                    AngularGradient(colors: [.orange, .pink, .purple, .blue, .cyan, .orange], center: .center)
                )
                .frame(width: GlassMetrics.iconSymbolBox, height: GlassMetrics.iconSymbolBox)
        }
        .glassIconButton(isOn: panels.showsIntelligence, size: .extraLarge)
        .help(Text(verbatim: "Apple Intelligence"))
        .accessibilityLabel(Text(verbatim: "Apple Intelligence"))
    }
}

/// Colour or grey, as the symbol shows: a palette while scanning in colour (in one colour: Scan is the step's one
/// tinted symbol), a half-filled circle in grey. One press switches.
private struct GlassColorToggle: View {
    @Environment(AppState.self) private var state
    /// The palette's width at the symbol height (measured 20–21 pt on the Mac); the half circle centres in it.
    private static let symbolWidth = GlassMetrics.symbolHeight * 1.25

    var body: some View {
        let isColor = state.settings.color == .color
        Button { withAnimation { state.settings.color = isColor ? .gray : .color } } label: {
            GlassStepSplitButton.tapArea(
                // One box for both symbols (no shift, owner's choice); the system's replace effect swaps them.
                GlassStepSplitButton.symbol(isColor ? "paintpalette.fill" : "circle.lefthalf.filled", height: GlassMetrics.symbolHeight)
                    .frame(width: Self.symbolWidth).contentTransition(.symbolEffect(.replace))
            )
        }
        .disabled(state.scanner.isScanning)
        .help(Text(verbatim: state.settings.color.title))
        .accessibilityLabel(Text("Color"))
        .accessibilityValue(Text(verbatim: state.settings.color.title))
    }
}
