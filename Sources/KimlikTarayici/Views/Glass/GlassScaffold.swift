import KimlikCore
import SwiftUI

/// The frame all three types share: a glass pane, the buttons of the step under it on the window's axis, and one row of
/// information under those. What differs between ID Cards, Photos and Documents is only what goes in the pane and on
/// the buttons. Everything in it is a system control.
struct GlassScaffold<Pane: View, Buttons: View>: View {
    @ViewBuilder let pane: Pane
    @ViewBuilder let buttons: Buttons
    @Environment(AppState.self) private var state

    var body: some View {
        pane
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A scroll view's content runs on into the safe area (under the toolbar and the bottom bar): keep it
            // inside the pane.
            .clipShape(.rect(cornerRadius: GlassMetrics.paneRadius))
            .glassEffect(.clear, in: .rect(cornerRadius: GlassMetrics.paneRadius))
            // Over the pane, not in the bottom bar, so the buttons never move for it.
            .overlay(alignment: .top) { GlassNotice() }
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
                    .transition(.blurReplace)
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
        .controlSize(.large)
        // The first button would otherwise start with the keyboard focus ring around it.
        .focusEffectDisabled()
        .padding(.horizontal, GlassMetrics.margin)
        .padding(.vertical, GlassMetrics.unit * 2)
        .onChange(of: state.board.warning) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
    }

    private var steps: some View {
        steps(stacked: false)
    }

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
    let action: () -> Void

    /// The width of every step button. Two must fit side by side on a 402 pt iPhone inside the 24 pt margins.
    #if os(macOS)
    static let width: CGFloat = 176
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
                    if let startOver { Button(loc("New Batch Scan"), action: startOver) }
                    Button(loc("Clear All…")) { state.confirmsClearAll = true }
                        .disabled(!state.canClearAll)
                } label: {
                    label
                } primaryAction: {
                    action()
                }
                // Without it the menu draws its own bezel and the prominent glass never reaches it.
                .menuStyle(.button)
            } else {
                Button(action: action) { label }
            }
        }
        .controlSize(.large)
        .glassStyle(prominent: isPrimary)
        // A menu sizes itself to its title unless told to fill the width it gets.
        .buttonSizing(.flexible)
        .frame(width: Self.width)
        .disabled(!isEnabled)
        .help(Text(verbatim: title))
    }

    private var label: some View {
        Text(verbatim: title).lineLimit(Self.lines).multilineTextAlignment(.center).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
    }
}

/// What a scan starts from, as one group like the type tabs above: colour, scan in the middle, resolution. One system
/// control group, so the three share a single glass capsule and the same width; the names are tooltips.
struct GlassStepSplitButton: View {
    let title: String
    var isPrimary = true
    var isEnabled = true
    let scan: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            GlassColorToggle()
            Button(action: scan) { Image(systemName: "doc.viewfinder").font(GlassMetrics.scanSymbolFont).frame(width: Self.segment) }
                .disabled(!isEnabled)
                .help(Text(verbatim: title))
                .accessibilityLabel(Text(verbatim: title))
            GlassResolutionButton()
        }
        // The three have the same width and one capsule of glass behind them, like the type tabs.
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
        .frame(height: GlassMetrics.controlHeight)
        .glassEffect(.regular.interactive(), in: .capsule)
    }

    /// The width of each of the three.
    static let segment = GlassMetrics.capsuleSegment
    /// The weight and colour of the type tabs above: semibold symbols in the primary colour.
    static let symbolFont = GlassMetrics.symbolFont
}

/// Reading from a file instead of the scanner: a round control next to the scanner's status.
private struct GlassImportButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { state.export.requestFiles() } label: {
            Image(systemName: "square.and.arrow.down").font(GlassStepSplitButton.symbolFont).foregroundStyle(.primary)
        }
            .glassIconButton()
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
            Text(verbatim: title).lineLimit(GlassStepButton.lines).multilineTextAlignment(.center).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity)
        }
        .menuStyle(.button)
        .controlSize(.large)
        .glassStyle(prominent: false)
        .buttonSizing(.flexible)
        .frame(width: GlassStepButton.width)
        .help(Text(verbatim: title))
    }
}

/// While a scan runs the step's buttons give way to one: the progress and a way out.
struct GlassCancelButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button(role: .cancel) { state.scanner.cancel() } label: {
            Label {
                if isProcessing {
                    // Cutting out the cards can take many seconds after the transfer: a spinner, not a stuck 100 %.
                    HStack(spacing: GlassMetrics.unit) {
                        ProgressView().controlSize(.small)
                        Text(verbatim: value).lineLimit(1).minimumScaleFactor(0.7)
                    }
                } else {
                    Text(verbatim: value).monospacedDigit()
                }
            } icon: {
                Image(systemName: "xmark")
            }
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .buttonStyle(.glass)
        .frame(width: GlassStepButton.width)
        .help(Text("Cancel"))
        .accessibilityLabel(Text("Cancel"))
        .accessibilityValue(Text(verbatim: value))
    }

    private var isProcessing: Bool { state.scanner.phase == .processing }

    private var value: String {
        isProcessing ? ScanPhase.processing.title : state.scanner.progress.formatted(.percent.precision(.fractionLength(0)))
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
        }
        .glassIconButton(isOn: panels.showsScanner)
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
        }
        .glassIconButton(isOn: panels.showsIntelligence)
        .help(Text(verbatim: "Apple Intelligence"))
        .accessibilityLabel(Text(verbatim: "Apple Intelligence"))
    }
}

/// Colour or grey, as the symbol shows: a palette in its own colours while the scan is in colour, a half-filled circle
/// in grey. One press switches.
private struct GlassColorToggle: View {
    @Environment(AppState.self) private var state
    private static let symbolFont = GlassStepSplitButton.symbolFont

    var body: some View {
        let isColor = state.settings.color == .color
        Button { state.settings.color = isColor ? .gray : .color } label: {
            if isColor {
                Image(systemName: "paintpalette.fill").font(Self.symbolFont)
                    .frame(width: GlassStepSplitButton.segment)
            } else {
                Image(systemName: "circle.lefthalf.filled").font(Self.symbolFont).frame(width: GlassStepSplitButton.segment)
            }
        }
        .disabled(state.scanner.isScanning)
        .help(Text(verbatim: state.settings.color.title))
        .accessibilityLabel(Text("Color"))
        .accessibilityValue(Text(verbatim: state.settings.color.title))
    }
}

/// The resolution as a button that says it ("300 dpi"); it opens the system's sliding tabs with every value the scanner
/// offers, and closes once one is chosen.
private struct GlassResolutionButton: View {
    @Environment(AppState.self) private var state
    @State private var isOpen = false

    var body: some View {
        Button { isOpen.toggle() } label: {
            Text(verbatim: "\(state.scanner.effectiveDPI) dpi").font(GlassMetrics.symbolFont).foregroundStyle(.primary)
                .lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, GlassMetrics.unit)
                .frame(width: GlassStepSplitButton.segment)
        }
        .disabled(state.scanner.isScanning)
        .help(Text(verbatim: "\(loc("Resolution")): \(state.scanner.effectiveDPI) dpi"))
        .accessibilityLabel(Text("Resolution"))
        .accessibilityValue(Text(verbatim: "\(state.scanner.effectiveDPI) dpi"))
        .popover(isPresented: $isOpen) {
            Picker("Resolution", selection: Bindable(state.settings).dpi) {
                ForEach(state.connection.resolutions, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            .pickerStyle(.tabs)
            .labelsHidden()
            .fixedSize()
            .padding(GlassMetrics.unit)
            .onChange(of: state.settings.dpi) { isOpen = false }
            // A small popover on iPhone too, instead of a sheet over the whole screen.
            .presentationCompactAdaptation(.popover)
        }
    }
}
