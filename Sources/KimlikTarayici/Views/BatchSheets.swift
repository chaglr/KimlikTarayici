#if os(macOS)
import KimlikCore
import SwiftUI

/// After a batch: "How should they be saved?", then for separate pages "Card k of N – What did you scan?" one card at a time.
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
        .themeSheet()
    }
}

private struct BatchLayoutChoiceView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private var count: Int { state.batch.session.items.count }
    private var onPage: Int { state.deck.scannedCardCount + count }
    private var plan: PagePlan { state.batch.onePDFPlan }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Batch scan").sectionHeader()
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: loc("\(count) IDs found")).font(.title.weight(.semibold))
                Text("Save them together in one PDF, or each card separately?")
                    .font(.title3).foregroundStyle(Theme.textSecondary)
            }
            HStack(alignment: .top, spacing: 12) {
                ChoiceTile(
                    title: loc("One PDF"), systemImage: "doc.text",
                    detail: onePageDetail + " " + loc("File name: \(CardDeck.generalFileName(count: onPage)).pdf"),
                    note: onePageNote
                ) { state.batch.chooseOnePage() }
                ChoiceTile(
                    title: loc("Separate pages"), systemImage: "doc.on.doc",
                    detail: loc("Each card in its own A4 PDF. I'll ask for each card's type in turn; every file is named after its type."),
                    note: nil
                ) { state.batch.chooseSeparatePages() }
            }
            HStack {
                Spacer()
                Button("Later") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
    }

    private var onePageDetail: String {
        state.settings.overflow == .newPage
            ? loc("""
                All cards in one PDF: front on the left, back on the right, one below the other; \
                cards that do not fit on A4 go on the next page.
                """)
            : loc("All cards on one A4 page: front on the left, back on the right, one below the other.")
    }

    private var onePageNote: String? {
        var parts: [String] = []
        if state.deck.scannedCardCount > 0 {
            parts.append(loc("Added next to the \(state.deck.scannedCardCount) cards already in the list."))
        }
        // The real plan, not a card count: cards without a back take half the room.
        let plan = plan
        if plan.pages.count > 1 || (plan.pages.first?.scale ?? 1) < 1 {
            parts.append(loc("At real size, an A4 page holds at most \(OutputSettings.realSizeCardLimit) cards."))
            parts.append(OutputSettings.overflowNote(state.settings.overflow))
        }
        if plan.pages.count > 1 { parts.append(loc("Pages: \(plan.pages.count)")) }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }
}

/// A big choice as a surface tile; hovering tints it with the accent.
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
                .font(.largeTitle)
                .foregroundStyle(highlighted ? Theme.accent : Theme.textSecondary)
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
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

/// "Card k of N – What did you scan?" with that card's sides and the template tiles.
private struct BatchNamingView: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    private var index: Int { state.batch.session.namingIndex }
    private var item: BatchItem? { state.batch.session.items.indices.contains(index) ? state.batch.session.items[index] : nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: loc("Card \(index + 1) of \(state.batch.session.items.count)")).sectionHeader()
            Text("What did you scan?").font(.title.weight(.semibold))
            HStack(spacing: 10) {
                CardThumbnail(image: item?.front.thumbnail, placeholder: CardSide.front.title, maxWidth: 200)
                CardThumbnail(image: item?.back?.thumbnail, placeholder: loc("No back"), maxWidth: 200)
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
                Button(index == 0 ? loc("Go Back") : loc("Previous Card")) { state.batch.previousCard() }
                Spacer()
                Button("Later") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: index)
    }
}
#endif
