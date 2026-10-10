import KimlikCore
import SwiftUI

/// Batch mode: the step header, one row per card found (front and back), and the actions of the step.
struct BatchWorkspace: View {
    @Environment(AppState.self) private var state

    private var batch: BatchSession { state.batch.session }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            ZStack {
                BatchCardList(batch: batch)
                if state.scanner.isScanning {
                    ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress) { state.scanner.cancel() }
                        .transition(.opacity)
                }
            }
            .clipShape(.rect(cornerRadius: 16))
            .background(Theme.surface, in: .rect(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                state.scanner.isScanning ? Theme.accent : Theme.separator, lineWidth: 1
            ))
            .frame(maxHeight: .infinity)
            if let warning = state.board.recognitionWarning {
                WarningBanner(text: warning) { state.board.warning = nil }
            }
            if batch.hasPairingMismatch {
                WarningBanner(text: StatusBoard.pairingWarning)
            }
            actions
            StatusLine(text: state.board.status)
        }
        .padding(14)
        .animation(.easeInOut(duration: 0.3), value: state.scanner.isScanning)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(verbatim: "\(batch.phase.number)")
                .font(.title3.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Theme.onAccent)
                .frame(width: 30, height: 30)
                .background(Theme.accent, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(batch.phase.title).font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(batch.phase.instruction)
                    .font(.callout)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if !batch.items.isEmpty {
                Text(verbatim: loc("\(batch.items.count) cards"))
                    .font(.callout.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Theme.accentFill, in: .capsule)
            }
        }
        .padding(.horizontal, 4)
    }

    private var actions: some View {
        HStack(spacing: 8) {
            if batch.phase == .backs {
                if batch.backCountMismatch != nil {
                    Button("Continue Anyway") { state.batch.acceptMismatchedBacks() }
                        .disabled(state.scanner.isScanning)
                }
                Button("No back") { state.batch.skipBacks() }
                    .disabled(state.scanner.isScanning)
                    .help("The cards have no back (e.g. a passport): continue with the fronts only")
            }
            if batch.phase == .choosing { layoutChoice }
            if batch.phase == .naming {
                Button("Name Cards", systemImage: "list.bullet.clipboard") { Task { await state.batch.runStep() } }
                    .buttonStyle(.glassProminent)
                    .tint(Theme.primaryGlass)
                    .disabled(state.scanner.isScanning)
            }
            if batch.phase == .done { doneActions }
            Spacer(minLength: 8)
            if batch.phase != .done, batch.phase != .fronts || !batch.items.isEmpty {
                Button("Start Over", systemImage: "arrow.counterclockwise") { state.batch.restart() }
                    .disabled(state.scanner.isScanning)
                    .help("Discard this batch scan and start again with the fronts; cards already added to the list stay")
            }
        }
    }

    /// The layout question, always reachable here even when the sheet was closed with "Later".
    @ViewBuilder
    private var layoutChoice: some View {
        Button("One PDF", systemImage: "doc.text") { state.batch.chooseOnePage() }
            .buttonStyle(.glassProminent)
            .tint(Theme.primaryGlass)
        Button("Separate pages", systemImage: "doc.on.doc") { state.batch.chooseSeparatePages() }
            .buttonStyle(.glass)
    }

    /// Separate PDFs are written to a folder (the one primary action); a one-PDF batch is saved and printed
    /// from the panel (⌘S, ⌘P). Either way the choice can be changed.
    @ViewBuilder
    private var doneActions: some View {
        if batch.layout == .separatePages {
            Button(batch.savedFolder == nil ? loc("Save to Folder…") : loc("Save Again…"), systemImage: "folder") {
                state.export.requestFolderExport()
            }
            .buttonStyle(.glassProminent)
            .tint(Theme.primaryGlass)
        }
        Button("How to Save?") { state.batch.changeLayout() }
            .buttonStyle(.glass)
            .disabled(state.scanner.isScanning)
    }
}

/// The cards in glass order: number, front, back; dashed placeholders for what is still to be scanned.
private struct BatchCardList: View {
    @Environment(AppState.self) private var state
    let batch: BatchSession

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                if batch.items.isEmpty {
                    ForEach(1...2, id: \.self) { number in
                        row(number: number, front: nil, back: nil, name: nil)
                    }
                    .opacity(0.7)
                } else {
                    ForEach(Array(batch.items.enumerated()), id: \.element.id) { index, item in
                        row(number: index + 1, front: item.front.thumbnail, back: item.back?.thumbnail,
                            name: recognizedType(at: index, item: item) ?? item.template?.name)
                    }
                }
            }
            .padding(14)
        }
        .scrollIndicators(.automatic)
    }

    private func recognizedType(at index: Int, item: BatchItem) -> String? {
        guard state.intelligence.policy.recognizeDocuments else { return nil }
        if batch.committedCardIDs.indices.contains(index) {
            return state.deck.cards.first { $0.id == batch.committedCardIDs[index] }?.cardInfo?.docType.title
        }
        return item.cardInfo?.docType.title
    }

    private func row(number: Int, front: CGImage?, back: CGImage?, name: String?) -> some View {
        HStack(spacing: 14) {
            Text(verbatim: "\(number)")
                .font(.title3.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(front == nil ? Theme.textTertiary : Theme.textPrimary)
                .frame(width: 30)
            CardThumbnail(image: front, placeholder: CardSide.front.title)
            CardThumbnail(image: back, placeholder: backPlaceholder(hasFront: front != nil))
            if let name {
                Text(name).font(.callout.weight(.medium)).foregroundStyle(Theme.accent).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private func backPlaceholder(hasFront: Bool) -> String {
        switch batch.phase {
        case .fronts, .backs: CardSide.back.title
        case .choosing, .naming, .done: hasFront ? loc("No back") : CardSide.back.title
        }
    }
}

/// A scanned side at card proportions, or a dim static beam in a dashed outline while it is still missing.
struct CardThumbnail: View {
    /// The side's thumbnail (`SideImage.thumbnail`).
    let image: CGImage?
    let placeholder: String
    var maxWidth: CGFloat = 220

    var body: some View {
        ZStack {
            if let image {
                // Labelled with the side ("Front"/"Back") so VoiceOver announces what was scanned.
                Image(image, scale: 1, label: Text(placeholder))
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 6))
                    .padding(6)
            } else {
                VStack(spacing: 2) {
                    Text(placeholder).sectionHeader()
                    ScanBeam(intensity: 0.3)
                }
                .padding(.horizontal, 10)
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .frame(maxWidth: maxWidth)
        .background(Theme.background, in: .rect(cornerRadius: 10))
        .overlay {
            if image == nil {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Theme.separator, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            } else {
                RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.separator, lineWidth: 1)
            }
        }
    }
}
