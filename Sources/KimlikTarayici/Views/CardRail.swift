import KimlikCore
import SwiftUI

/// Mint-style navigation rail: one item per document on the page, "Add Card" at the bottom in Single mode.
struct CardRail: View {
    @Environment(AppState.self) private var state
    @State private var showsAddMenu = false

    var body: some View {
        VStack(spacing: 6) {
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(state.deck.cards) { card in
                        cardItem(card)
                    }
                }
                .padding(.vertical, 10)
            }
            .scrollIndicators(.never)
            .disabled(state.scanner.isScanning)

            if state.scanMode == .single {
                Button {
                    showsAddMenu = true
                } label: {
                    RailItem(title: loc("Add Card")) {
                        Image(systemName: "plus").font(.system(size: 18, weight: .light))
                    }
                }
                .buttonStyle(.railItem(selected: false))
                .disabled(state.scanner.isScanning)
                .help("Add a card to the page")
                .popover(isPresented: $showsAddMenu, arrowEdge: .trailing) {
                    AddCardMenu { showsAddMenu = false }
                }
            }
        }
        .padding(.horizontal, 6)
        .padding(.bottom, 12)
        .frame(width: 76)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(0.02))
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.surfaceStroke).frame(width: 1)
        }
    }

    private func cardItem(_ card: CardEntry) -> some View {
        let isSelected = card.id == state.deck.selectedCardID
        let isScanning = state.scanner.isScanning && state.scanMode == .single && state.deck.selectedCard.id == card.id
        return Button {
            state.deck.selectedCardID = card.id
        } label: {
            RailItem(title: card.name) {
                CardRailIcon(card: card, isSelected: isSelected, isScanning: isScanning)
            }
        }
        .buttonStyle(.railItem(selected: isSelected))
        .help(Text(verbatim: "\(card.name) – \(progress(of: card))"))
        .contextMenu {
            Menu("Type") {
                ForEach(state.templates.all) { template in
                    Button(template.name) { state.deck.setTemplate(template, for: card.id) }
                }
            }
            Button("Remove", role: .destructive) {
                state.deck.removeCard(card.id)
            }
            .disabled(state.deck.cards.count < 2)
        }
    }

    private func progress(of card: CardEntry) -> String {
        let front = card.images[.front] == nil ? "–" : "✓"
        guard card.hasBack else { return loc("Front \(front)") }
        let back = card.images[.back] == nil ? "–" : "✓"
        return loc("Front \(front) · Back \(back)")
    }
}

/// Icon above a tiny label; the look (lime when selected, hover) comes from `.railItem(selected:)`.
struct RailItem<Icon: View>: View {
    let title: String
    @ViewBuilder var icon: Icon

    var body: some View {
        VStack(spacing: 5) {
            icon.frame(width: 42, height: 28)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.middle)
        }
        .frame(width: 64)
    }
}

/// Thumbnail of the front scan (or a card symbol) with a small lime check when the card is complete.
private struct CardRailIcon: View {
    let card: CardEntry
    let isSelected: Bool
    let isScanning: Bool

    var body: some View {
        Group {
            if let front = card.images[.front]?.thumbnail {
                Image(decorative: front, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .clipShape(.rect(cornerRadius: 3))
                    .overlay(
                        RoundedRectangle(cornerRadius: 3)
                            .strokeBorder(isSelected ? Theme.accent : Theme.surfaceStroke, lineWidth: 1)
                    )
            } else {
                Image(systemName: "person.text.rectangle").font(.system(size: 20, weight: .light))
            }
        }
        .frame(width: 42, height: 28)
        .overlay(alignment: .topTrailing) {
            if isScanning {
                ProgressView().controlSize(.mini).offset(x: 6, y: -6)
            } else if card.isComplete {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(Color.black, Theme.accent)
                    .offset(x: 5, y: -5)
            }
        }
    }
}

/// Popover listing the templates to add a card with, plus "decide after scanning".
private struct AddCardMenu: View {
    @Environment(AppState.self) private var state
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Add Card").themeLabel().padding(.horizontal, 10).padding(.bottom, 6)
            ForEach(state.templates.all) { template in
                AddCardRow(title: template.name, detail: template.hasBack ? loc("front + back") : loc("front only")) {
                    state.deck.addCard(template)
                    close()
                }
            }
            Rectangle().fill(Theme.surfaceStroke).frame(height: 1).padding(.vertical, 6)
            AddCardRow(title: loc("Choose type after scanning"), detail: nil) {
                state.deck.addCard()
                close()
            }
        }
        .padding(12)
        .frame(width: 260)
        .presentationBackground(Theme.background)
    }
}

private struct AddCardRow: View {
    let title: String
    let detail: String?
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundStyle(isHovered ? Theme.accent : Theme.textPrimary)
                Spacer(minLength: 8)
                if let detail { Text(detail).font(.caption).foregroundStyle(Theme.textTertiary) }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isHovered ? Theme.accentSoft : .clear, in: .rect(cornerRadius: 8))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}
