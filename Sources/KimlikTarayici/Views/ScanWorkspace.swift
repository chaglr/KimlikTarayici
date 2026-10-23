#if os(macOS)
import KimlikCore
import SwiftUI

/// Every card of the page as a group: its front above its back, both in the ID-1 proportion, numbered in the
/// order they are scanned. The groups sit side by side and scroll sideways; warnings and the status line stay
/// underneath.
struct ScanWorkspace: View {
    @Environment(AppState.self) private var state

    private static let tileRatio = CardGeometry.id1LongSide / CardGeometry.id1ShortSide
    private static let tileWidths: ClosedRange<CGFloat> = 200...380
    /// Height a group needs besides its two tiles: header, gaps, padding and the scroll bar.
    private static let groupChrome: CGFloat = 96

    /// Page number of each card's first side: card by card, front then back, like the scanning order.
    private var firstNumbers: [CardEntry.ID: Int] {
        var next = 1
        var numbers: [CardEntry.ID: Int] = [:]
        for card in state.deck.cards {
            numbers[card.id] = next
            next += card.sides.count
        }
        return numbers
    }

    var body: some View {
        VStack(spacing: 12) {
            GeometryReader { proxy in
                let tileHeight = (proxy.size.height - Self.groupChrome) / 2
                let tileWidth = min(max(tileHeight * Self.tileRatio, Self.tileWidths.lowerBound), Self.tileWidths.upperBound)
                ScrollViewReader { reader in
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 14) {
                            ForEach(state.deck.cards) { card in
                                CardGroup(card: card, firstNumber: firstNumbers[card.id] ?? 1, tileWidth: tileWidth)
                                    .id(card.id)
                            }
                        }
                        .padding(.bottom, 8)
                        // Centred while the groups fit; they scroll sideways once they do not.
                        .frame(minWidth: proxy.size.width, alignment: .center)
                    }
                    .scrollIndicators(.automatic)
                    .onChange(of: state.deck.selectedCardID) { _, id in
                        guard let id else { return }
                        withAnimation(.smooth) { reader.scrollTo(id, anchor: .center) }
                    }
                }
            }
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

/// One card in its own window: the name on top, the front and the back stacked below it. Clicking it
/// selects the card, so scanning and editing apply to it.
private struct CardGroup: View {
    let card: CardEntry
    let firstNumber: Int
    let tileWidth: CGFloat
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isSelected: Bool { state.deck.selectedCardID == card.id }
    /// A card nothing was scanned for shows one call to action instead of two empty tiles; the tiles open
    /// with the first image, and stay while a scan runs so its progress has a place.
    private var showsPrompt: Bool {
        card.sides.allSatisfy { card.images[$0] == nil } && !(isSelected && state.scanner.isScanning)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: select) {
                HStack(spacing: 6) {
                    Text(card.name).font(.headline).lineLimit(1)
                    Spacer(minLength: 0)
                    if card.isComplete {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(Theme.onAccent, Theme.accent)
                            .accessibilityHidden(true)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            VStack(spacing: 10) {
                if showsPrompt, let side = card.sides.first {
                    ScanPrompt(side: side, width: tileWidth, isSelected: isSelected, onSelect: select)
                        .transition(.blurReplace)
                } else {
                    ForEach(Array(card.sides.enumerated()), id: \.element) { offset, side in
                        SideTile(card: card, side: side, number: firstNumber + offset, width: tileWidth)
                    }
                    .transition(.blurReplace)
                }
            }
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: showsPrompt)
        }
        .padding(12)
        .frame(width: tileWidth + 24)
        // Concentric with the tiles: group radius = tile radius + padding.
        .background(Theme.surface, in: .rect(cornerRadius: 24))
        .overlay(
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(isSelected ? Theme.accent.opacity(0.6) : Theme.separator, lineWidth: isSelected ? 1.5 : 1)
        )
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func select() {
        // A running scan writes to the selected card: it must not change under it.
        guard !state.scanner.isScanning else { return }
        state.deck.selectedCardID = card.id
    }
}

/// Stands in for the two empty tiles of a card that has no scan yet: one call to action, as tall as the pair.
private struct ScanPrompt: View {
    let side: CardSide
    let width: CGFloat
    let isSelected: Bool
    let onSelect: () -> Void
    @Environment(AppState.self) private var state

    private static let cornerRadius: CGFloat = 12
    private var height: CGFloat { 2 * width * CardGeometry.id1ShortSide / CardGeometry.id1LongSide + 10 }

    var body: some View {
        VStack(spacing: 14) {
            CardOutlineIllustration().frame(maxWidth: 120, maxHeight: 76)
            Text(verbatim: loc("Next: \(side.title)")).font(.title3.weight(.semibold))
            if isSelected {
                Button { Task { await state.scanNext() } } label: {
                    Label(loc("Scan"), systemImage: "scanner")
                }
                .buttonStyle(.glassProminent)
                .tint(Theme.primaryGlass)
                .controlSize(.large)
                .disabled(!state.scanner.canStart)
            }
        }
        .frame(width: width, height: height)
        .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: Self.cornerRadius))
        .overlay(RoundedRectangle(cornerRadius: Self.cornerRadius).strokeBorder(
            isSelected ? Theme.accent : Theme.separator,
            style: StrokeStyle(lineWidth: isSelected ? 1.5 : 1, dash: isSelected ? [6, 4] : [])
        ))
        .contentShape(.rect)
        .onTapGesture(perform: onSelect)
        .accessibilityElement(children: .contain)
    }
}

/// One side of a card in the ID-1 proportion: the image (drag to crop by hand) with its controls, and the
/// number of its place in the scanning order.
struct SideTile: View {
    let card: CardEntry
    let side: CardSide
    let number: Int
    let width: CGFloat
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var flashing = false

    private static let cornerRadius: CGFloat = 12
    private var isSelectedCard: Bool { state.deck.selectedCardID == card.id }
    private var image: ScanImage? { card.images[side]?.current }
    private var isScanningThis: Bool { isSelectedCard && state.scanner.scanningSide == side }
    /// The side that "Scan Next" fills: marked with the accent so the order is clear.
    private var isNext: Bool {
        guard let step = state.deck.nextStep else { return false }
        return step.card.id == card.id && step.side == side
    }
    /// The scanned image's own proportion, fitted into the ID-1 tile; an ID-1 card while the side is empty.
    private var cardRatio: CGFloat {
        guard let size = image?.pixelSize, size.height > 0 else { return CardGeometry.id1LongSide / CardGeometry.id1ShortSide }
        return size.width / size.height
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: Self.cornerRadius).fill(Color.primary.opacity(0.05))
            content
                .frame(maxWidth: .infinity)
                .aspectRatio(cardRatio, contentMode: .fit)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .scaleEffect(flashing ? 0.97 : 1)
                .opacity(flashing ? 0.6 : 1)
            if isScanningThis {
                ScanProgressOverlay(phase: state.scanner.phase, progress: state.scanner.progress) { state.scanner.cancel() }
                    .clipShape(.rect(cornerRadius: Self.cornerRadius))
                    .transition(.opacity)
            }
            if image != nil && !isScanningThis { controls.padding(8) }
        }
        .frame(width: width, height: width * CardGeometry.id1ShortSide / CardGeometry.id1LongSide)
        .overlay(alignment: .topLeading) { caption.padding(6) }
        // The side scanned next gets a dashed accent outline (an open slot); a solid one would double the
        // selected group's border.
        .overlay(RoundedRectangle(cornerRadius: Self.cornerRadius).strokeBorder(
            isScanningThis || flashing || isNext ? Theme.accent : Theme.separator,
            style: StrokeStyle(lineWidth: isNext ? 1.5 : 1, dash: isNext && !isScanningThis && !flashing ? [6, 4] : [])
        ))
        .onChange(of: state.scanner.scanningSide) { old, new in
            guard isSelectedCard, old == side, new == nil, image != nil else { return }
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
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: "\(number). \(card.name) – \(side.title)"))
    }

    /// The scan-order number and the side's name, with the size once the card is cut out.
    private var caption: some View {
        HStack(spacing: 6) {
            Text(verbatim: "\(number)")
                .font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(Theme.onAccent)
                .frame(minWidth: 20, minHeight: 20)
                .background(Theme.accent, in: .circle)
            Text(side.title).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            if let size = image?.sizeInMillimeters {
                Text(verbatim: size.millimetresText)
                    .font(.caption2).monospacedDigit().foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.trailing, 8)
        .background(.regularMaterial, in: .capsule)
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private var content: some View {
        if let image {
            CropImageView(image: image) { rect in
                // The edit applies to the selected card, so select this one first.
                state.deck.selectedCardID = card.id
                Task { await state.deck.crop(side, to: rect) }
            }
            .allowsHitTesting(!state.scanner.isScanning)
        } else {
            emptyState
        }
    }

    /// A still card outline with a dim beam (never animated) and the hint.
    private var emptyState: some View {
        VStack(spacing: 6) {
            CardOutlineIllustration().frame(maxWidth: 80, maxHeight: 50)
            // Said once, on the side that is scanned next; four identical captions were noise.
            if isNext {
                Text("Not scanned yet").font(.callout.weight(.semibold)).foregroundStyle(Theme.textSecondary)
            }
        }
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }

    /// A scanned side gets "Rescan", rotate and reset. Files are added from the toolbar, not per side.
    private var controls: some View {
        HStack(spacing: 14) {
            Button("Rescan", systemImage: "scanner") {
                state.deck.selectedCardID = card.id
                Task { await state.scanner.scan(side) }
            }
            .disabled(!state.scanner.canStart)
            .help("Scan this side")
            Button("Rotate", systemImage: "rotate.right") {
                state.deck.selectedCardID = card.id
                Task { await state.deck.rotate(side) }
            }
            .help("Rotate 90°")
            Button("Reset", systemImage: "arrow.uturn.backward") {
                state.deck.selectedCardID = card.id
                Task { await state.deck.reset(side) }
            }
            .help("Reset the crop; then drag around the card to select it by hand")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        // Results must not land on the wrong card while a scan runs.
        .disabled(state.scanner.isScanning)
        .font(.callout.weight(.medium))
        .foregroundStyle(Theme.textPrimary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .themeGlass(in: .capsule)
    }
}
#endif
