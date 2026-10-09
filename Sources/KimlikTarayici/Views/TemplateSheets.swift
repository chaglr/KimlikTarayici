import KimlikCore
import SwiftUI

/// "Ne taradınız?" – asked once after the first scan of a card whose type is not known yet.
struct TemplatePickerSheet: View {
    let cardID: CardEntry.ID
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Belge türü").themeLabel()
            Text("Ne taradınız?").font(Theme.display(34))
            Text("Belge türünü seçin; PDF ve dosya adı bu adı kullanır.").foregroundStyle(Theme.textSecondary)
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
                Button("Sonra seç") { dismiss() }
                    .buttonStyle(.pill)
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(26)
        .frame(width: 540)
        .mintSheet()
    }
}

/// A template as a dark tile; hovering lights it lime.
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
                .font(.system(size: 18, weight: .light))
                .foregroundStyle(highlighted ? Theme.accent : Theme.textSecondary)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(template.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                Text(template.hasBack ? loc("Ön + arka yüz") : loc("Yalnız ön yüz"))
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer(minLength: 0)
        }
    }
}

/// The user's own templates with delete, plus a form to add more (Settings › Kalıplar).
struct TemplateManagerContent: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Belge türleri").themeLabel()
            Text(loc("Hazır kalıplar: \(DocumentTemplate.builtIn.map(\.name).formatted(.list(type: .and)))"))
                .font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if state.templates.custom.isEmpty {
                Text("Henüz kendi kalıbınız yok.").foregroundStyle(Theme.textTertiary)
            } else {
                VStack(spacing: 0) {
                    ForEach(state.templates.custom) { template in
                        HStack {
                            Text(template.name).font(.system(size: 14, weight: .medium))
                            Text(template.hasBack ? loc("ön + arka") : loc("yalnız ön")).foregroundStyle(Theme.textSecondary)
                            Spacer()
                            Button("Kalıbı sil", systemImage: "trash", role: .destructive) {
                                state.templates.remove(template)
                            }
                            .buttonStyle(.themeIcon)
                            .help("Kalıbı sil")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                    }
                }
                .themeSurface(cornerRadius: 14)
            }
            SheetDivider()
            NewTemplateForm { _ in }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Adds a German template; names are stored in plain ASCII (ü → ue, ß → ss).
struct NewTemplateForm: View {
    @Environment(AppState.self) private var state
    let onAdd: (DocumentTemplate) -> Void
    @State private var name = ""
    @State private var hasBack = true
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Yeni kalıp").themeLabel()
            HStack(spacing: 10) {
                TextField("örn. Fuehrungszeugnis", text: $name)
                    .themeField()
                    .onSubmit(add)
                Toggle("Arka yüzü var", isOn: $hasBack)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .tint(Theme.accent)
                    .fixedSize()
                Button("Ekle", action: add)
                    .buttonStyle(.pill)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if let message {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func add() {
        guard let template = state.templates.add(name: name, hasBack: hasBack) else {
            message = loc("Bu adla bir kalıp zaten var veya ad boş.")
            return
        }
        message = loc("\(template.name) eklendi.")
        name = ""
        onAdd(template)
    }
}

struct SheetDivider: View {
    var body: some View {
        Rectangle().fill(Theme.surfaceStroke).frame(height: 1)
    }
}

extension View {
    /// Black starfield sheet in dark appearance with the lime accent.
    func mintSheet() -> some View {
        foregroundStyle(Theme.textPrimary)
            .tint(Theme.accent)
            .background { StarfieldBackground() }
            .presentationBackground(Theme.background)
            .preferredColorScheme(.dark)
    }
}
