#if os(macOS)
import BeamScanCore
import SwiftUI

/// Sidebar list of the documents on the page, with "Add Card" at the bottom in Single mode.
struct CardRail: View {
    @Environment(AppState.self) private var state
    @Environment(\.undoManager) private var undoManager
    var body: some View {
        list
        .onDeleteCommand { state.deleteSelection(undoManager: undoManager) }
        .onKeyPress(.deleteForward) {
            guard state.canDeleteSelection else { return .ignored }
            state.deleteSelection(undoManager: undoManager)
            return .handled
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        // The soft edge under the toolbar made the toolbar items flash when the list opened or closed.
        .scrollEdgeEffectHidden(true, for: .top)
        .tint(Theme.accent) // selection highlight follows the app accent, not the system blue
        .disabled(state.scanner.isScanning)
        .frame(width: 190)
        .frame(maxHeight: .infinity)
    }

    /// Batch mode shows the batch's own cards until they are saved into the list; Single mode and a saved
    /// batch show the list itself.
    @ViewBuilder
    private var list: some View {
        if state.scanMode == .multi, state.batch.session.phase != .done {
            List {
                Section("Cards") {
                    ForEach(Array(state.batch.session.items.enumerated()), id: \.element.id) { index, item in
                        cardRow(state.batch.railEntry(item, number: index + 1), isEditable: false)
                    }
                }
            }
            .overlay {
                if state.batch.session.items.isEmpty {
                    Text("Scanned cards appear here.")
                        .font(.callout)
                        .foregroundStyle(Theme.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(16)
                }
            }
        } else {
            List(selection: Bindable(state.deck).selectedCardID) {
                Section("Cards") {
                    ForEach(state.deck.cards) { card in
                        cardRow(card).tag(card.id)
                    }
                }
            }
        }
    }

    private func cardRow(_ card: CardEntry, isEditable: Bool = true) -> some View {
        let isScanning = isEditable && state.scanner.isScanning && state.scanMode == .single
            && state.deck.selectedCard.id == card.id
        return HStack(spacing: 10) {
            CardRailIcon(card: card, isScanning: isScanning)
                .modifier(IntelligenceGlow(active: IntelligenceActivity.shared.isRecognizing(card.id), cornerRadius: 3))
            VStack(alignment: .leading, spacing: 1) {
                Text(card.name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if state.intelligence.policy.recognizeDocuments, let type = card.cardInfo?.documentType {
                    Text(verbatim: type).font(.caption).foregroundStyle(Theme.textSecondary)
                }
                if isEditable, state.intelligence.policy.suggestFileNames, card.needsName,
                   !IntelligenceActivity.shared.isRecognizing(card.id) {
                    CardNameField(cardID: card.id)
                }
                Text(verbatim: progress(of: card))
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: card.name))
        .accessibilityValue(Text(verbatim: accessibilityProgress(of: card)))
        .help(Text(verbatim: "\(card.name) – \(progress(of: card))"))
        .contextMenu {
            if isEditable {
                Menu("Type") {
                    ForEach(state.templates.all) { template in
                        Button(template.name) { state.deck.setTemplate(template, for: card.id) }
                    }
                }
                Button("Remove", role: .destructive) {
                    state.deck.selectedCardID = card.id
                    state.deleteSelection(undoManager: undoManager)
                }

            }
        }
    }

    /// Asks for a name when neither the model nor a template gave one; Return stores it.
    private struct CardNameField: View {
        @Environment(AppState.self) private var state
        let cardID: CardEntry.ID
        @State private var text = ""

        var body: some View {
            TextField("Name this card", text: $text)
                .textFieldStyle(.plain)
                .font(.caption)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(.quaternary, in: .rect(cornerRadius: 5))
                .onSubmit {
                    state.deck.setName(text, for: cardID)
                    text = ""
                }
        }
    }

    private func progress(of card: CardEntry) -> String {
        let front = card.images[.front] == nil ? "–" : "✓"
        guard card.hasBack else { return loc("Front \(front)") }
        let back = card.images[.back] == nil ? "–" : "✓"
        return loc("Front \(front) · Back \(back)")
    }

    /// Scan progress and recognition details for the combined accessibility row.
    private func accessibilityProgress(of card: CardEntry) -> String {
        var parts = [spokenProgress(of: card)]
        if state.intelligence.policy.recognizeDocuments, let type = card.cardInfo?.documentType {
            parts.append(type)
        }
        if IntelligenceActivity.shared.isRecognizing(card.id) { parts.append(loc("Running")) }
        return parts.joined(separator: ", ")
    }

    /// `progress(of:)` in words, because VoiceOver reads the check and dash marks literally.
    private func spokenProgress(of card: CardEntry) -> String {
        let front = card.images[.front] == nil ? loc("Front not scanned") : loc("Front scanned")
        guard card.hasBack else { return front }
        let back = card.images[.back] == nil ? loc("Back not scanned") : loc("Back scanned")
        return [front, back].formatted(.list(type: .and))
    }
}

/// Thumbnail of the front scan (or a card symbol) with a small accent check when the card is complete.
private struct CardRailIcon: View {
    let card: CardEntry
    let isScanning: Bool

    var body: some View {
        Group {
            if let front = card.images[.front]?.thumbnail {
                Image(decorative: front, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 3))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.separator, lineWidth: 1))
            } else {
                Image(systemName: "person.text.rectangle")
                    .font(.title3)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 36, height: 24)
        .overlay(alignment: .topTrailing) {
            if isScanning {
                ProgressView().controlSize(.mini).offset(x: 6, y: -6)
            } else if card.isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(Theme.onAccent, Theme.accent)
                    .offset(x: 5, y: -5)
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
