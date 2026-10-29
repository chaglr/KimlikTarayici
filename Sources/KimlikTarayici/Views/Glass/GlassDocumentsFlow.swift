import KimlikCore
import SwiftUI

/// Documents in the shared frame: the same pane, buttons and information row as ID Cards. Paper goes through the
/// feeder or onto the glass, every sheet becomes a page, and the pages are saved as one PDF.
struct GlassDocumentsFlow: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var showsOutput = false

    private var documents: DocumentsController { state.documents }
    /// A4, portrait.
    private static let ratio: CGFloat = 210 / 297

    var body: some View {
        let step = GlassStep.collection(state, isEmpty: documents.pages.isEmpty)
        GlassScaffold {
            pane(step)
        } buttons: {
            buttons(step)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: step)
        .sheet(isPresented: $showsOutput) { GlassOutputSheet() }
        .outputSheetCommand(canSave: documents.canSave, canPrint: false) { showsOutput = true }
    }

    /// Pages already scanned stay on the pane while more are added; the scanner reports no preview here.
    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            if documents.pages.isEmpty {
                if step == .ready {
                    GlassHintPane(mode: .documents, text: loc("Load the paper face up in the feeder, or scan a single page on the glass."))
                        .transition(.blurReplace)
                } else {
                    GlassFindingPane().transition(.blurReplace)
                }
            } else {
                GlassTileGrid(
                    images: documents.pages.map { ($0.thumbnail ?? $0.image).cgImage }, ratio: Self.ratio,
                    label: { loc("Page \($0) of \($1)") },
                    ids: documents.pages.map(\.id), selection: Bindable(documents).selectedID, actions: tileActions
                )
                .transition(.blurReplace)
            }
        }
    }

    @ViewBuilder
    private func buttons(_ step: GlassStep) -> some View {
        switch step {
        case .finding, .scanning:
            GlassCancelButton()
        case .done:
            GlassStepMenu(title: loc("Add Pages")) { scanMenu }
            GlassStepButton(title: loc("Save PDF"), isPrimary: true, isEnabled: documents.canSave) { showsOutput = true }
        default:
            GlassStepButton(title: loc("Scan Glass Page"), isEnabled: documents.canEdit) { scan(.platen) }
            GlassStepSplitButton(title: loc("Scan Feeder"), isEnabled: documents.canEdit) { scan(.feeder) }
        }
    }

    @ViewBuilder
    private var scanMenu: some View {
        Button(loc("Scan Feeder")) { scan(.feeder) }
        Button(loc("Scan Glass Page")) { scan(.platen) }
        Divider()
        Button("From File", systemImage: "square.and.arrow.down") { state.export.requestFiles() }
            .disabled(state.scanner.isScanning || state.isImporting)
        Button(loc("Add to Existing PDF…"), systemImage: "doc.badge.plus") { state.export.importRequest = .existingPDF }
            .disabled(!documents.canSave)
        Divider()
        Button(loc("Clear All…")) { state.confirmsClearAll = true }
            .disabled(!state.canClearAll)
    }

    /// The classic grid's page actions; the delete goes through the window's undoable path.
    @ViewBuilder
    private func tileActions(_ index: Int) -> some View {
        let id = documents.pages[index].id
        Group {
            Button(loc("Rotate 90°"), systemImage: "rotate.right") { Task { await documents.rotate(id, undoManager: undoManager) } }
            Button(loc("Move Page Earlier"), systemImage: "arrow.left") { documents.move(id, by: -1, undoManager: undoManager) }
                .disabled(index == 0)
            Button(loc("Move Page Later"), systemImage: "arrow.right") { documents.move(id, by: 1, undoManager: undoManager) }
                .disabled(index == documents.pages.count - 1)
            Divider()
            Button(loc("Delete"), systemImage: "trash", role: .destructive) {
                documents.selectedID = id
                state.deleteSelection(undoManager: undoManager)
            }
        }
        .disabled(!documents.canEdit)
    }

    private func scan(_ source: ScanInputSource) { Task { await documents.scan(from: source) } }
}
