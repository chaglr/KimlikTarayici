import KimlikCore
import SwiftUI

/// After a batch: "Nasıl kaydedilsin?", then for separate pages "Kart k / N – Ne taradınız?" one card at a time.
struct BatchSaveSheet: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Group {
            // Stays on the naming page while the sheet closes after the last card.
            let session = state.batch.session
            if session.phase == .naming || (session.phase == .done && session.layout == .separatePages) {
                BatchNamingView()
            } else {
                BatchLayoutChoiceView()
            }
        }
        .padding(26)
        .frame(width: 600)
        .mintSheet()
    }
}

private struct BatchLayoutChoiceView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private var count: Int { state.batch.session.items.count }
    private var onPage: Int { state.deck.scannedCardCount + count }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: loc("Çoklu tarama") + " · " + loc("\(count) kart")).themeLabel()
            Text("Nasıl kaydedilsin?").font(Theme.display(34))
            HStack(alignment: .top, spacing: 12) {
                ChoiceTile(
                    title: loc("Tek PDF"), systemImage: "doc.text",
                    detail: onePageDetail + " " + loc("Dosya adı: \(CardDeck.generalFileName(count: onPage)).pdf"),
                    note: onePageNote
                ) { state.batch.chooseOnePage() }
                ChoiceTile(
                    title: loc("Ayrı sayfalar"), systemImage: "doc.on.doc",
                    detail: loc("Her kart kendi A4 PDF'inde. Kartların türünü sırayla soracağım; her dosya o türün adını alır."),
                    note: nil
                ) { state.batch.chooseSeparatePages() }
            }
            HStack {
                Spacer()
                Button("Sonra") { dismiss() }
                    .buttonStyle(.pill)
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var onePageDetail: String {
        state.settings.overflow == .newPage
            ? loc("Tüm kartlar tek PDF'te: ön yüz solda, arka yüz sağda, alt alta; A4'e sığmayanlar sonraki sayfaya geçer.")
            : loc("Tüm kartlar tek A4'te: ön yüz solda, arka yüz sağda, alt alta.")
    }

    private var onePageNote: String? {
        var parts: [String] = []
        if state.deck.scannedCardCount > 0 { parts.append(loc("Listedeki \(state.deck.scannedCardCount) kartın yanına eklenir.")) }
        if onPage > OutputSettings.realSizeCardLimit {
            parts.append(loc("A4'e gerçek boyutta en fazla \(OutputSettings.realSizeCardLimit) kart sığar."))
            parts.append(OutputSettings.overflowNote(state.settings.overflow))
        }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// A big choice as a dark tile; hovering lights it lime.
private struct ChoiceTile: View {
    let title: String
    let systemImage: String
    let detail: String
    let note: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ChoiceTileLabel(title: title, systemImage: systemImage, detail: detail, note: note)
        }
        .buttonStyle(HoverTileButtonStyle(cornerRadius: 16, padding: 16))
    }
}

private struct ChoiceTileLabel: View {
    let title: String
    let systemImage: String
    let detail: String
    let note: String?
    @Environment(\.isTileHighlighted) private var highlighted

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .ultraLight))
                .foregroundStyle(highlighted ? Theme.accent : Theme.textSecondary)
            Text(title).font(Theme.display(26))
            Text(detail).font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let note {
                Text(note).font(.caption).foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
    }
}

/// "Kart k / N – Ne taradınız?" with that card's sides and the template tiles.
private struct BatchNamingView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private var index: Int { state.batch.session.namingIndex }
    private var item: BatchItem? { state.batch.session.items.indices.contains(index) ? state.batch.session.items[index] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: loc("Kart \(index + 1) / \(state.batch.session.items.count)")).themeLabel()
            Text("Ne taradınız?").font(Theme.display(34))
            HStack(spacing: 10) {
                CardThumbnail(image: item?.front.thumbnail, placeholder: CardSide.front.title, maxWidth: 200)
                CardThumbnail(image: item?.back?.thumbnail, placeholder: loc("Arka yüz yok"), maxWidth: 200)
            }
            .id(index)
            .transition(.opacity)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                ForEach(state.templates.all) { template in
                    TemplateTile(template: template) { state.batch.nameCard(template) }
                }
            }
            SheetDivider()
            NewTemplateForm { state.batch.nameCard($0) }
            HStack {
                Button(index == 0 ? loc("Geri") : loc("Önceki kart")) { state.batch.previousCard() }
                    .buttonStyle(.pill)
                Spacer()
                Button("Sonra") { dismiss() }
                    .buttonStyle(.pill)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: index)
    }
}
