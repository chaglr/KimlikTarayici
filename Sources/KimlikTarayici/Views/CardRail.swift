import KimlikCore
import SwiftUI

/// Mint-style navigation rail: one item per document on the page, "Kart Ekle" and "Kalıplar" at the bottom.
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

            Button {
                showsAddMenu = true
            } label: {
                RailItem(title: loc("Kart Ekle")) {
                    Image(systemName: "plus").font(.system(size: 18, weight: .light))
                }
            }
            .buttonStyle(.plain)
            .keyboardShortcut("n")
            .disabled(state.scanner.isScanning)
            .help("Sayfaya kart ekle (⌘N)")
            .popover(isPresented: $showsAddMenu, arrowEdge: .trailing) {
                AddCardMenu { showsAddMenu = false }
            }

            Button {
                state.showsTemplateManager = true
            } label: {
                RailItem(title: loc("Kalıplar")) {
                    Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .light))
                }
            }
            .buttonStyle(.plain)
            .help("Kalıpları yönet")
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
            RailItem(title: card.name, isSelected: isSelected) {
                CardRailIcon(card: card, isSelected: isSelected, isScanning: isScanning)
            }
        }
        .buttonStyle(.plain)
        .help(Text(verbatim: "\(card.name) – \(progress(of: card))"))
        .contextMenu {
            Menu("Tür") {
                ForEach(state.templates.all) { template in
                    Button(template.name) { state.deck.setTemplate(template, for: card.id) }
                }
            }
            Button("Kaldır", role: .destructive) {
                state.deck.removeCard(card.id)
            }
            .disabled(state.deck.cards.count < 2)
        }
    }

    private func progress(of card: CardEntry) -> String {
        let front = card.images[.front] == nil ? "–" : "✓"
        guard card.hasBack else { return loc("Ön \(front)") }
        let back = card.images[.back] == nil ? "–" : "✓"
        return loc("Ön \(front) · Arka \(back)")
    }
}

/// Icon above a tiny label; the selected item is lime on a lime-tinted rounded square.
struct RailItem<Icon: View>: View {
    let title: String
    var isSelected = false
    @ViewBuilder var icon: Icon
    @State private var isHovered = false

    var body: some View {
        VStack(spacing: 5) {
            icon.frame(width: 42, height: 28)
            Text(title)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .truncationMode(.middle)
        }
        .foregroundStyle(isSelected ? Theme.accent : (isHovered ? Theme.textPrimary : Theme.textSecondary))
        .padding(.vertical, 8)
        .frame(width: 64)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(isSelected ? Theme.accentSoft : (isHovered ? Theme.surface : .clear))
        )
        .contentShape(.rect(cornerRadius: 12))
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isSelected)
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
            Text("Kart Ekle").themeLabel().padding(.horizontal, 10).padding(.bottom, 6)
            ForEach(state.templates.all) { template in
                AddCardRow(title: template.name, detail: template.hasBack ? loc("ön + arka") : loc("yalnız ön")) {
                    state.deck.addCard(template)
                    close()
                }
            }
            Rectangle().fill(Theme.surfaceStroke).frame(height: 1).padding(.vertical, 6)
            AddCardRow(title: loc("Türü taradıktan sonra seç"), detail: nil) {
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
