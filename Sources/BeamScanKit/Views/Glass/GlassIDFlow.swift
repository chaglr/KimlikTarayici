import BeamScanCore
import SwiftUI

/// Where the ID flow is. One flow for one card or many: the cards go on the glass, a quick preview finds them, the
/// full scan reads the fronts, the user flips them, the backs are read and paired, and the pairs go to A4.
enum GlassStep: Equatable {
    case ready, finding, scanning, flip, mismatch, done

    @MainActor
    init(_ state: AppState) {
        if state.scanner.isScanning {
            switch state.scanner.phase {
            case .scanning, .processing: self = .scanning
            default: self = .finding
            }
        } else {
            let session = state.batch.session
            switch session.phase {
            case .fronts: self = .ready
            case .backs: self = session.backCountMismatch == nil ? .flip : .mismatch
            case .choosing, .naming, .done: self = .done
            }
        }
    }
}

extension GlassStep {
    /// The steps of Photos and Documents, which have no fronts and backs: empty, working, or holding a collection.
    @MainActor
    static func collection(_ state: AppState, isEmpty: Bool) -> GlassStep {
        guard state.scanner.isScanning else { return isEmpty ? .ready : .done }
        switch state.scanner.phase {
        case .scanning, .processing: return .scanning
        default: return .finding
        }
    }
}

/// ID Cards in the shared frame.
struct GlassIDFlow: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var showsOutput = false
    /// One namespace for the scan and the grid, so the cards slide from the glass to their places, and for the zoom.
    @Namespace private var zoom
    /// A backs pass ran: as the grid comes back each new back turns over onto its card once, as the user turned it on the glass.
    @State private var backsArrived = false

    private var batch: BatchController { state.batch }

    var body: some View {
        let step = GlassStep(state)
        GlassScaffold {
            pane(step)
        } buttons: {
            buttons(step)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: step)
        // Set when the backs pass starts: the scan's end and the grid's first frame are one update, too late for onChange.
        .onChange(of: state.scanner.scanningSide) { _, side in if side == .back { backsArrived = true } }
        // Only the grid that appears right after the backs pass turns them; a later rebuild (resize, tab, undo) does not.
        .task(id: step) {
            guard backsArrived, !state.scanner.isScanning else { return }
            try? await Task.sleep(for: .seconds(1))
            backsArrived = false
        }
        // The glass flow has no Single mode, but Cmd-1 can still pick it. An import sets it on purpose, so its cards
        // reach the output; leave that one alone.
        .onChange(of: state.scanMode, initial: true) { _, mode in
            if mode == .single, !state.isImporting { state.scanMode = .multi }
        }
        .onChange(of: batch.session.phase) { _, phase in
            // A new batch or the flip: say what to do next, as the hint pane and the flip grid show it.
            if phase == .fronts || phase == .backs { AccessibilityNotification.Announcement(phase.instruction).post() }
            guard phase == .choosing else { return }
            // The classic flow asks "one page or separate pages?" in a sheet. Here the answer is one PDF, and the
            // page options live in the output sheet.
            batch.session.showsChoice = false
            batch.chooseOnePage()
        }
        .sheet(isPresented: $showsOutput) { GlassOutputSheet() }
        .outputSheetCommand(canSave: state.canSave, canPrint: state.canSave) { showsOutput = true }
    }

    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            switch step {
            case .ready:
                GlassHintPane(mode: .single, title: loc("Place the cards face down on the glass"), text: GlassHintPane.spacing)
                    .transition(.opacity)
            case .finding: GlassFindingPane().transition(.opacity)
            // The cards slide from the glass to the grid (matched ids); only the rest fades, nothing blurs.
            case .scanning:
                GlassScanPreviewPane(preview: state.scanner.glassPreview, matchIDs: scanMatchIDs, namespace: zoom) {
                    loc("\($0) cards found.")
                }
                .transition(.opacity)
            case .flip, .mismatch, .done:
                GlassPairGrid(step: step, zoom: zoom, backsArrived: backsArrived).transition(.opacity)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ step: GlassStep) -> some View {
        switch step {
        case .ready:
            GlassStepSplitButton(title: batch.stepTitle, isEnabled: batch.canRunStep) {
                Task { await batch.runStep() }
            }
        case .finding, .scanning:
            GlassCancelButton(processing: batch.session.phase == .backs ? loc("Processing backs") : loc("Processing fronts"))
        case .flip:
            GlassStepButton(title: loc("Skip Backs"), startOver: newBatch) { batch.skipBacks() }
            GlassStepButton(title: batch.stepTitle, isPrimary: true, isEnabled: batch.canRunStep) {
                Task { await batch.runStep() }
            }
        case .mismatch:
            GlassStepButton(title: loc("Continue Anyway"), startOver: newBatch) { batch.acceptMismatchedBacks() }
            GlassStepButton(title: batch.stepTitle, isPrimary: true, isEnabled: batch.canRunStep) {
                Task { await batch.runStep() }
            }
        case .done:
            GlassStepButton(title: batch.stepTitle, offersClearAll: true, action: newBatch)
            saveButton
        }
    }

    /// Opens the output sheet; after the first save of the session it saves again in one click with the last settings
    /// to the last folder, and the sheet moves into its menu.
    @ViewBuilder
    private var saveButton: some View {
        if let last = state.export.lastSave {
            GlassStepButton(title: loc("Save PDF"), isPrimary: true, isEnabled: state.canSave && !state.export.isBusy,
                            menuItem: (loc("Save PDF…"), { showsOutput = true }),
                            help: loc("Saves to “\(last.folder.lastPathComponent)” with the last settings")) {
                Task { _ = await state.export.saveAgain(state.outputCards) }
            }
        } else {
            GlassStepButton(title: loc("Save PDF"), isPrimary: true, isEnabled: state.canSave) { showsOutput = true }
        }
    }

    /// The grid place of each card found on the glass: the n-th card is the n-th front, or its back in the backs pass.
    /// The fronts get their ids when they are stored, before the scan ends; a card beyond the fronts has none.
    private var scanMatchIDs: [String?] {
        guard let side = state.scanner.scanningSide, let count = state.scanner.glassPreview?.rects.count else { return [] }
        let items = batch.session.items
        return (0..<count).map { items.indices.contains($0) ? GlassCardFocus.matchID(items[$0].id, side) : nil }
    }

    /// A new scan starts clean: the cards of the last one leave the page, until Undo brings them back.
    private func newBatch() {
        batch.startOver(undoManager: undoManager)
    }
}

/// The cards in pairs, front beside back, in a centred grid; every card the same size. A front sits close to its
/// back and farther from the next card, so the pairs read as pairs. Too many for a readable size scroll instead.
/// Clicking a card zooms it into the pane on its own (`GlassCardFocus`).
private struct GlassPairGrid: View {
    let step: GlassStep
    let zoom: Namespace.ID
    let backsArrived: Bool
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Lives only while the grid is on screen, so a new scan always starts at the grid.
    @State private var focus: CardFocus?
    /// The flip instruction's measured height: in long languages it wraps to two lines, and the cards stay clear of it.
    @State private var chipHeight = GlassMetrics.chipHeight

    private let gap = GlassMetrics.unit * 3
    private let innerGap = GlassMetrics.unit
    private let smallestTile: CGFloat = 120

    /// The open focus, while its card is still in the batch.
    private var focused: CardFocus? {
        focus.flatMap { focus in state.batch.session.items.contains { $0.id == focus.itemID } ? focus : nil }
    }

    var body: some View {
        let focused = focused
        // The grid stays in the tree under the focus, so its scroll position survives and the zoom flies back to its tile.
        ZStack {
            grid.overlay(alignment: .top) { flipInstruction }
                .opacity(focused == nil ? 1 : 0).allowsHitTesting(focused == nil).accessibilityHidden(focused != nil)
            if let focused {
                GlassCardFocus(focus: focused, zoom: zoom) { next in
                    withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { self.focus = next }
                }
            }
        }
    }

    /// The flip step says what to do on screen, not only to VoiceOver, until the backs are scanned. A save's or a
    /// cancel's notice takes the same place for its few seconds.
    private var showsFlipInstruction: Bool { step == .flip && state.board.notice == nil }

    @ViewBuilder private var flipInstruction: some View {
        if showsFlipInstruction {
            Text(BatchPhase.backs.instruction)
                .font(.callout)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .padding(.horizontal, GlassMetrics.unit * 2)
                // Two lines in a long language keep clear of the capsule's top and bottom.
                .padding(.vertical, GlassMetrics.unit / 2)
                .frame(minHeight: GlassMetrics.chipHeight)
                .glassEffect(.regular, in: .capsule)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { chipHeight = $0 }
                .padding(.top, GlassMetrics.unit * 2)
                .padding(.horizontal, GlassMetrics.margin)
        }
    }

    private var grid: some View {
        GeometryReader { proxy in
            let items = state.batch.session.items
            // The instruction's band stays free of cards.
            let band = step == .flip ? chipHeight + GlassMetrics.unit * 2 : 0
            let space = CGSize(
                width: proxy.size.width - 2 * GlassMetrics.margin,
                height: proxy.size.height - 2 * GlassMetrics.margin - 2 * band
            )
            let fit = PairGridFit.best(
                count: items.count, size: space,
                metrics: .init(
                    ratio: GlassMetrics.cardRatio, gap: gap, caption: GlassMetrics.captionHeight,
                    maxTile: GlassMetrics.gridTileMaximum, innerGap: innerGap
                )
            )
            if fit.tile >= smallestTile {
                grid(items, columns: fit.columns, tile: fit.tile)
                    .frame(width: proxy.size.width, height: max(0, proxy.size.height - 2 * band))
                    .padding(.vertical, band)
            } else {
                let cell = 2 * smallestTile + innerGap
                ScrollView {
                    grid(items, columns: max(1, Int((space.width + gap) / (cell + gap))), tile: smallestTile)
                        .frame(maxWidth: .infinity)
                        .padding(GlassMetrics.margin)
                        .padding(.top, band)
                }
            }
        }
    }

    private func grid(_ items: [BatchItem], columns: Int, tile: CGFloat) -> some View {
        let rowStarts = Array(stride(from: 0, to: items.count, by: columns))
        return VStack(spacing: gap) {
            ForEach(rowStarts, id: \.self) { start in
                HStack(alignment: .top, spacing: gap) {
                    ForEach(start..<min(start + columns, items.count), id: \.self) { index in
                        cell(items[index], number: index + 1, tile: tile)
                    }
                }
            }
        }
    }

    /// The hidden grid gives its zoom ids to the focus view, so each id has one source on screen.
    private func matchID(_ item: BatchItem, _ side: CardSide) -> String? {
        focused == nil ? GlassCardFocus.matchID(item.id, side) : nil
    }

    private func cell(_ item: BatchItem, number: Int, tile: CGFloat) -> some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { focus = CardFocus(itemID: item.id) }
            } label: {
                HStack(spacing: innerGap) {
                    GlassImageTile(
                        image: item.front.thumbnail, placeholder: CardSide.front.title, width: tile,
                        matchID: matchID(item, .front), namespace: zoom
                    )
                    .overlay(alignment: .bottomLeading) { GlassReadabilityNote(issues: item.front.readability) }
                    GlassImageTile(
                        image: item.back?.thumbnail, placeholder: CardSide.back.title, width: tile,
                        matchID: matchID(item, .back), namespace: zoom
                    )
                    .overlay(alignment: .bottomLeading) { GlassReadabilityNote(issues: item.back?.readability ?? []) }
                    .modifier(GlassFlipIn(isActive: backsArrived && item.back != nil))
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(loc("Card \(number)"))
            .accessibilityValue([
                item.back == nil ? (step == .flip ? loc("Not scanned yet") : loc("No back")) : "",
                ReadabilityIssue.spoken(item.front.readability, side: .front),
                ReadabilityIssue.spoken(item.back?.readability ?? [], side: .back)
            ].filter { !$0.isEmpty }.joined(separator: " "))
            .accessibilityHint(loc("Shows this card on its own."))
            // The button above already says the number to VoiceOver.
            GlassCardCaption(item: item, number: number, speaksNumber: false)
        }
    }
}

/// The card's number, and what Apple Intelligence recognised on it.
struct GlassCardCaption: View {
    let item: BatchItem
    let number: Int
    var speaksNumber = true
    @Environment(AppState.self) private var state

    var body: some View {
        caption(item, number: number)
    }

    private func caption(_ item: BatchItem, number: Int) -> some View {
        let type = state.intelligence.policy.recognizeDocuments ? item.cardInfo?.documentType : nil
        // Number and type centre together under the pair (owner: everything on the axis); balancing the chip with
        // an invisible copy kept the number centred but let the chip hang past the pair's right edge.
        return HStack(spacing: GlassMetrics.unit) {
            Text(loc("Card \(number)")).font(.callout).foregroundStyle(.secondary).accessibilityHidden(!speaksNumber)
            if let type { typeChip(type) }
        }
        .fixedSize()
        // Under the card it names, not halfway to the next row.
        .frame(height: GlassMetrics.captionChipHeight)
        .padding(.top, GlassMetrics.captionHeight - GlassMetrics.captionChipHeight)
    }

    private func typeChip(_ type: String) -> some View {
        Label {
            Text(verbatim: type)
        } icon: {
            Image(systemName: "sparkles").foregroundStyle(.purple)
        }
        .font(.caption)
        .padding(.horizontal, GlassMetrics.unit + 2)
        .frame(height: GlassMetrics.captionChipHeight)
        .glassEffect(.regular, in: .capsule)
    }
}

extension ReadabilityIssue {
    var title: String { self == .blur ? loc("May be blurred") : loc("Glare") }
    var advice: String {
        self == .blur
            ? loc("This side may be blurred. Scan it again if the text is hard to read.")
            : loc("This side shows glare. Scan it again if the text is hard to read.")
    }

    /// What VoiceOver hears for a side that may be hard to read ("Front: This side may be blurred. …"), or "".
    static func spoken(_ issues: Set<Self>, side: CardSide) -> String {
        issues.isEmpty ? "" : loc("\(side.title): \(issues.sorted().map(\.advice).joined(separator: " "))")
    }
}

/// Advisory chips on a card side that may be blurred or show glare. Saving is never blocked; VoiceOver hears the
/// advice through the side's own accessibility value, so the chips are hidden from it.
struct GlassReadabilityNote: View {
    let issues: Set<ReadabilityIssue>

    var body: some View {
        GlassEffectContainer {
            VStack(alignment: .leading, spacing: GlassMetrics.unit / 2) {
                ForEach(issues.sorted(), id: \.self) { issue in
                    Label {
                        Text(issue.title)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
                    }
                    .font(.caption)
                    .padding(.horizontal, GlassMetrics.unit + 2)
                    .frame(height: GlassMetrics.chipHeight - GlassMetrics.unit)
                    .glassEffect(.regular, in: .capsule)
                    .help(issue.advice)
                }
            }
        }
        .padding(GlassMetrics.unit / 2)
        .accessibilityHidden(true)
    }
}

/// A back just scanned turns over onto its card (a system 3D rotation), the way the card was turned on the glass.
/// It turns once, when the grid comes back after the backs pass; with Reduce Motion it is simply there.
private struct GlassFlipIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double

    init(isActive: Bool) {
        _angle = State(initialValue: isActive ? -90 : 0)
    }

    func body(content: Content) -> some View {
        content
            .rotation3DEffect(.degrees(reduceMotion ? 0 : angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .onAppear {
                guard angle != 0 else { return }
                withAnimation(reduceMotion ? nil : .smooth(duration: 0.4)) { angle = 0 }
            }
    }
}
