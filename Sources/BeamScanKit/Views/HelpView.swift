import BeamScanCore
import SwiftUI

/// The help window: the localized `Help.md` from the app bundle, laid out as headings, lists and tables.
struct HelpView: View {
    private let blocks = HelpMarkdown.blocks(Self.loadMarkdown())

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                    HelpBlockView(block: block)
                }
            }
            .frame(maxWidth: Self.readableWidth, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
            .textSelection(.enabled)
        }
        .foregroundStyle(Theme.textPrimary)
        .background(Theme.background)
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 420)
        #endif
    }

    /// The help in the app's language, else English, else Turkish (the first language it was written in).
    static func loadMarkdown() -> String {
        let candidates = [
            Bundle.main.url(forResource: "Help", withExtension: "md"),
            Bundle.main.url(forResource: "Help", withExtension: "md", subdirectory: nil, localization: "en"),
            Bundle.main.url(forResource: "Help", withExtension: "md", subdirectory: nil, localization: "tr")
        ]
        for url in candidates.compactMap(\.self) {
            if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        }
        return loc("The help could not be loaded.")
    }

    /// Line length that stays comfortable to read in a wide window.
    private static let readableWidth: CGFloat = 760
}

private struct HelpBlockView: View {
    let block: HelpBlock

    var body: some View {
        switch block {
        case .heading(let level, let text):
            Text(inline(text))
                .font(level == 1 ? .largeTitle.bold() : level == 2 ? .title2.bold() : .title3.weight(.semibold))
                .padding(.top, level == 1 ? 0 : 12)
                .accessibilityAddTraits(.isHeader)
        case .paragraph(let text):
            Text(inline(text)).fixedSize(horizontal: false, vertical: true)
        case .listItem(let marker, let indent, let text):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(verbatim: marker).foregroundStyle(Theme.textSecondary).monospacedDigit()
                Text(inline(text)).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(indent) * 20)
        case .table(let rows):
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    GridRow {
                        ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                            Text(inline(cell)).fontWeight(index == 0 ? .semibold : .regular)
                        }
                    }
                    if index == 0 { Divider() }
                }
            }
            .padding(12)
            .themeSurface(cornerRadius: 10)
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}

/// Help menu: opens the help window instead of the system's "no help available" message.
struct HelpCommands: Commands {
    let guide: GuideState
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .help) {
            Button("Show Guide") {
                openWindow(id: "main")
                guide.isPresented = true
            }
            Button("Beam Scan Help") { openWindow(id: HelpView.windowID) }
                .keyboardShortcut("?", modifiers: .command)
        }
    }
}

extension HelpView {
    static let windowID = "help"
}
