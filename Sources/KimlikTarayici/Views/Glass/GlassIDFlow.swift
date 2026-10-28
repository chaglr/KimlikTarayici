import KimlikCore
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
    @State private var showsOutput = false

    private var batch: BatchController { state.batch }

    var body: some View {
        let step = GlassStep(state)
        GlassScaffold {
            pane(step)
        } buttons: {
            buttons(step)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: step)
        .onAppear { if state.scanMode == .single { state.scanMode = .multi } }
        .onChange(of: batch.session.phase) { _, phase in
            guard phase == .choosing else { return }
            // The classic flow asks "one page or separate pages?" in a sheet. Here the answer is one PDF, and the
            // page options live in the output sheet.
            batch.session.showsChoice = false
            batch.chooseOnePage()
        }
        .sheet(isPresented: $showsOutput) { GlassOutputSheet() }
    }

    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            switch step {
            case .ready: GlassHintPane(mode: .single, text: BatchPhase.fronts.instruction).transition(.blurReplace)
            case .finding: GlassFindingPane().transition(.blurReplace)
            case .scanning: GlassScanPreviewPane { loc("\($0) cards found.") }.transition(.blurReplace)
            case .flip, .mismatch, .done: GlassPairGrid(step: step).transition(.blurReplace)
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
            GlassCancelButton()
        case .flip:
            GlassStepButton(title: loc("No back"), startOver: newBatch) { batch.skipBacks() }
            GlassStepButton(title: batch.stepTitle, isPrimary: true, isEnabled: batch.canRunStep) {
                Task { await batch.runStep() }
            }
        case .mismatch:
            GlassStepButton(title: loc("Continue Anyway"), startOver: newBatch) { batch.acceptMismatchedBacks() }
            GlassStepButton(title: batch.stepTitle, isPrimary: true, isEnabled: batch.canRunStep) {
                Task { await batch.runStep() }
            }
        case .done:
            GlassStepButton(title: batch.stepTitle, action: newBatch)
            GlassStepButton(title: loc("Save PDF"), isPrimary: true, isEnabled: state.canSave) { showsOutput = true }
        }
    }

    /// A new scan starts clean: the cards of the last one leave the page.
    private func newBatch() {
        state.deck.remove(state.deck.cards.map(\.id))
        batch.restart()
    }
}

/// The cards in pairs, front beside back, in a centred grid; every card the same size. A front sits close to its
/// back and farther from the next card, so the pairs read as pairs. Too many for a readable size scroll instead.
private struct GlassPairGrid: View {
    let step: GlassStep
    @Environment(AppState.self) private var state

    private let gap = GlassMetrics.unit * 3
    private let innerGap = GlassMetrics.unit
    private let smallestTile: CGFloat = 120

    var body: some View {
        GeometryReader { proxy in
            let items = state.batch.session.items
            let space = CGSize(
                width: proxy.size.width - 2 * GlassMetrics.margin, height: proxy.size.height - 2 * GlassMetrics.margin
            )
            let fit = PairGridFit.best(
                count: items.count, size: space,
                metrics: .init(
                    ratio: GlassMetrics.cardRatio, gap: gap, caption: GlassMetrics.chipHeight, maxTile: 260, innerGap: innerGap
                )
            )
            if fit.tile >= smallestTile {
                grid(items, columns: fit.columns, tile: fit.tile).frame(width: proxy.size.width, height: proxy.size.height)
            } else {
                let cell = 2 * smallestTile + innerGap
                ScrollView {
                    grid(items, columns: max(1, Int((space.width + gap) / (cell + gap))), tile: smallestTile)
                        .frame(maxWidth: .infinity)
                        .padding(GlassMetrics.margin)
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

    private func cell(_ item: BatchItem, number: Int, tile: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: innerGap) {
                GlassImageTile(image: item.front.thumbnail, placeholder: CardSide.front.title, width: tile)
                GlassImageTile(
                    image: item.back?.thumbnail, placeholder: CardSide.back.title, width: tile,
                    isNext: item.back == nil && step == .flip
                )
            }
            caption(item, number: number)
        }
    }

    /// The card's number, and what Apple Intelligence recognised on it.
    private func caption(_ item: BatchItem, number: Int) -> some View {
        HStack(spacing: GlassMetrics.unit) {
            Text(loc("Card \(number)")).font(.callout)
            if state.intelligence.policy.recognizeDocuments, let type = item.cardInfo?.documentType {
                Label {
                    Text(verbatim: type)
                } icon: {
                    Image(systemName: "sparkles").foregroundStyle(.purple)
                }
                .font(.caption)
                .padding(.horizontal, GlassMetrics.unit + 2)
                .frame(height: GlassMetrics.chipHeight - GlassMetrics.unit)
                .glassEffect(.regular, in: .capsule)
            }
        }
        .frame(height: GlassMetrics.chipHeight)
    }
}
