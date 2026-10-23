#if os(macOS)
import KimlikCore
import SwiftUI

/// "What did you scan?" – asked once after the first scan of a card whose type is not known yet.
struct TemplatePickerSheet: View {
    let cardID: CardEntry.ID
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Document type").sectionHeader()
            Text("What did you scan?").font(.title.weight(.semibold))
            Text("Choose the document type; the PDF and its file name use this name.").foregroundStyle(Theme.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 10)], spacing: 10) {
                ForEach(state.templates.all) { template in
                    TemplateTile(template: template) {
                        state.deck.setTemplate(template, for: cardID)
                        dismiss()
                    }
                }
            }
            SheetDivider()
            NewTemplateForm { template in
                state.deck.setTemplate(template, for: cardID)
                dismiss()
            }
            HStack {
                Spacer()
                Button("Choose Later") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(26)
        .frame(width: 540)
        .themeSheet()
    }
}

/// A template as a surface tile; hovering tints it with the accent.
struct TemplateTile: View {
    let template: DocumentTemplate
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            TemplateTileLabel(template: template)
        }
        .buttonStyle(.hoverTile)
    }
}

private struct TemplateTileLabel: View {
    let template: DocumentTemplate
    @Environment(\.isTileHighlighted) private var highlighted

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: template.hasBack ? "rectangle.on.rectangle" : "rectangle")
                .font(.title3)
                .foregroundStyle(highlighted ? Theme.accent : Theme.textSecondary)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(template.name).font(.body.weight(.medium)).lineLimit(1)
                Text(template.hasBack ? loc("Front + back") : loc("Front only"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// The user's own templates with delete, plus a form to add more (Settings › Templates).
struct TemplateManagerContent: View {
    @Environment(AppState.self) private var state
    /// The template waiting for the user to confirm its deletion.
    @State private var pendingDeletion: DocumentTemplate?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Document types").sectionHeader()
            Text(loc("Built-in templates: \(DocumentTemplate.builtIn.map(\.name).formatted(.list(type: .and)))"))
                .font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if state.templates.custom.isEmpty {
                Text("You have no templates of your own yet.").foregroundStyle(Theme.textTertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(state.templates.custom) { template in
                        HStack {
                            Text(template.name).font(.body.weight(.medium))
                            Text(template.hasBack ? loc("front + back") : loc("front only")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Delete Template", systemImage: "trash", role: .destructive) {
                                pendingDeletion = template
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.borderless)
                            .help("Delete Template")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        // Names the row, so VoiceOver tells the identical "Delete Template" buttons apart.
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(Text(verbatim: template.name))
                    }
                }
                .themeSurface(cornerRadius: 14)
            }
            SheetDivider()
            NewTemplateForm { _ in }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .confirmationDialog(
            Text(verbatim: loc("Delete “\(pendingDeletion?.name ?? "")”?")),
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            presenting: pendingDeletion
        ) { template in
            Button("Delete", role: .destructive) { state.templates.remove(template) }
            Button("Cancel", role: .cancel) {}
        } message: { template in
            Text(verbatim: loc("The template “\(template.name)” will be deleted. This cannot be undone."))
        }
    }
}

/// Adds a German template; names are stored in plain ASCII (umlauts become ae/oe/ue, ß becomes ss).
struct NewTemplateForm: View {
    @Environment(AppState.self) private var state
    let onAdd: (DocumentTemplate) -> Void
    @State private var name = ""
    @State private var hasBack = true
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("New template").sectionHeader()
            HStack(spacing: 10) {
                TextField("e.g. Fuehrungszeugnis", text: $name)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(add)
                Toggle("Has a back", isOn: $hasBack)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Theme.accent)
                    .fixedSize()
                Button("Add", action: add)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func add() {
        guard let template = state.templates.add(name: name, hasBack: hasBack) else {
            message = loc("A template with this name already exists, or the name is empty.")
            return
        }
        message = loc("\(template.name) added.")
        name = ""
        onAdd(template)
    }
}

struct SheetDivider: View {
    var body: some View {
        Divider()
    }
}

extension View {
    /// Sheet on the window background with the app accent; follows the system appearance.
    func themeSheet() -> some View {
        foregroundStyle(Theme.textPrimary)
            .tint(Theme.accent)
            .presentationBackground(Theme.background)
    }
}
#endif
