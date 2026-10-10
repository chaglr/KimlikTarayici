import KimlikCore
import SwiftUI

/// Front and back of the selected card side by side, with warnings and the status line underneath.
struct ScanWorkspace: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 12) {
            Spacer(minLength: 0)
            HStack(alignment: .top, spacing: 12) {
                SideTile(side: .front)
                SideTile(side: .back)
            }
            Spacer(minLength: 0)
            if let warning = state.board.recognitionWarning {
                WarningBanner(text: warning) { state.board.warning = nil }
            }
            if state.deck.hasPairingMismatch {
                WarningBanner(text: StatusBoard.pairingWarning)
            }
            StatusLine(text: state.board.status)
        }
        .padding(14)
        .alert(
            Text(verbatim: loc("\(state.scanner.severalCards?.count ?? 0) IDs found")),
            isPresented: Binding(
                get: { state.scanner.severalCards != nil },
                set: { if !$0 { state.scanner.severalCards = nil } }
            ),
            presenting: state.scanner.severalCards
        ) { found in
            Button("Scan as Batch") { Task { await state.scanSeveralAsBatch(found) } }
                .keyboardShortcut(.defaultAction)
            Button("Only the Largest") { Task { await state.scanLargestOnly(found) } }
            Button("Cancel", role: .cancel) { state.dismissSeveralCards() }
        } message: { found in
            Text(verbatim: loc("""
                Scan all \(found.count) together: the fronts now, then the backs; then choose one page or \
                separate files. Or scan only the largest card.
                """))
        }
    }
}

/// One side of the card: the image (drag to crop by hand) with its controls on a raised surface.
struct SideTile: View {
    let side: CardSide
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flashing = false

    private var isUsed: Bool { state.deck.selectedCard.sides.contains(side) }
    private var image: ScanImage? { state.deck.image(for: side) }
    private var isScanningThis: Bool { state.scanner.scanningSide == side }
    /// The scanned image's own proportion; an ID-1 card while the side is still empty.
    private var cardRatio: CGFloat {
        guard let size = image?.pixelSize, size.height > 0 else { return CardGeometry.id1LongSide / CardGeometry.id1ShortSide }
        return size.width / size.height
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(side.title).sectionHeader()
                Spacer()
                if let size = image?.sizeInMillimeters {
                    Text(verbatim: size.millimetresText)
                        .font(.caption).monospacedDigit().foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, 4)
            ZStack(alignment: .bottom) {
                // Card-shaped tiles (3:2) keep the layout compact instead of tall empty panels.
                RoundedRectangle(cornerRadius: 16).fill(Theme.surface)
                content
                    .frame(maxWidth: .infinity)
                    // The card keeps its own proportion and sits in an equal 12 pt inset on all four sides.
                    .aspectRatio(cardRatio, contentMode: .fit)
                    .padding(12)
                    .scaleEffect(flashing ? 0.97 : 1)
                    .opacity(flashing ? 0.6 : 1)
                if isScanningThis {
                    ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress) { state.scanner.cancel() }
                        .clipShape(.rect(cornerRadius: 16))
                        .transition(.opacity)
                }
                if isUsed && image != nil && !isScanningThis { controls.padding(10) }
            }
            // The height follows the card's proportion; without this the tile stretched to fill the whole column.
            .fixedSize(horizontal: false, vertical: true)
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(
                isScanningThis || flashing ? Theme.accent : Theme.separator, lineWidth: 1
            ))
        }
        .onChange(of: state.scanner.scanningSide) { old, new in
            guard old == side, new == nil, image != nil else { return }
            flashing = true
        }
        // Briefly dims and springs the freshly scanned image in.
        .task(id: flashing) {
            guard flashing else { return }
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.5, dampingFraction: 0.65)) {
                flashing = false
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !isUsed {
            emptyState(title: loc("No back"), detail: loc("This document type is single-sided."), illustrated: false)
        } else if let image {
            CropImageView(image: image) { rect in Task { await state.deck.crop(side, to: rect) } }
                .allowsHitTesting(!state.scanner.isScanning)
        } else {
            emptyState(
                title: loc("Not scanned yet"), detail: loc("Place the card on the glass and click “Scan Next”."), illustrated: true
            )
        }
    }

    /// A still card outline with a dim beam (never animated), the title and a hint.
    private func emptyState(title: String, detail: String, illustrated: Bool) -> some View {
        VStack(spacing: 8) {
            if illustrated {
                CardOutlineIllustration().frame(maxWidth: 120, maxHeight: 76)
            }
            Text(title).font(.headline).foregroundStyle(Theme.textSecondary)
            Text(detail).font(.caption).foregroundStyle(Theme.textTertiary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    /// A scanned side gets "Rescan", rotate and reset. Files are added from the top bar, not per side.
    private var controls: some View {
        HStack(spacing: 14) {
            if image != nil {
                Button("Rescan", systemImage: "scanner") {
                    Task { await state.scanner.scan(side) }
                }
                .disabled(!state.scanner.canStart)
                .help("Scan this side")
            }
            if image != nil {
                Button("Rotate", systemImage: "rotate.right") { Task { await state.deck.rotate(side) } }
                    .labelStyle(.iconOnly)
                    .help("Rotate 90°")
                Button("Reset", systemImage: "arrow.uturn.backward") { Task { await state.deck.reset(side) } }
                    .labelStyle(.iconOnly)
                    .help("Reset the crop; then drag around the card to select it by hand")
            }
        }
        .buttonStyle(.borderless)
        // Results must not land on the wrong card while a scan runs.
        .disabled(state.scanner.isScanning)
        .font(.callout.weight(.medium))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .themeGlass(in: .capsule)
    }
}
