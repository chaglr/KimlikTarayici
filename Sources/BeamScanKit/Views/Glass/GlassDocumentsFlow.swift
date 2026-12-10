import BeamScanCore
import SwiftUI

/// Documents in the shared frame: the same pane, buttons and information row as ID Cards. Paper goes through the
/// feeder or onto the glass, every sheet becomes a page, and the pages are saved as one PDF.
struct GlassDocumentsFlow: View {
    @Environment(AppState.self) private var state
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.undoManager) private var undoManager
    @State private var showsOutput = false
    /// Where the running scan reads from: the beam follows a scan head under the glass, never the feeder.
    @State private var source: ScanInputSource?
    /// The page whose crop is being placed.
    @State private var croppingID: DocumentPage.ID?

    private var documents: DocumentsController { state.documents }
    private var canScanFeeder: Bool { state.connection.canScanFeeder }
    private static let ratio = GlassMetrics.pageRatio
    /// Larger than a photo's: a page is tall and its text has to stay readable in a large window.
    private static let pageTileMaximum: CGFloat = 400

    var body: some View {
        let step = GlassStep.collection(state, isEmpty: documents.pages.isEmpty)
        GlassScaffold(showsBeam: source != .feeder) {
            pane(step)
        } buttons: {
            buttons(step)
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: step)
        .sheet(isPresented: $showsOutput) { GlassOutputSheet() }
        .sheet(isPresented: Binding(get: { croppingID != nil }, set: { if !$0 { croppingID = nil } })) {
            if let id = croppingID, let page = documents.pages.first(where: { $0.id == id }) {
                CornerCropSheet(image: page.source, corners: page.corners) { corners in
                    Task { await documents.crop(id, corners: corners, undoManager: undoManager) }
                }
            }
        }
        .outputSheetCommand(canSave: documents.canSave, canPrint: false) { showsOutput = true }
    }

    /// Pages already scanned stay on the pane while more are added; the scanner reports no preview here.
    private func pane(_ step: GlassStep) -> some View {
        ZStack {
            if documents.pages.isEmpty {
                if step == .ready {
                    // A scanner without an A4 feeder is told to use the glass before a scan fails, not after.
                    GlassHintPane(
                        mode: .documents,
                        title: canScanFeeder ? loc("Load the pages face up in the feeder") : loc("Place the page face down on the glass"),
                        text: canScanFeeder ? loc("Or scan a single page on the glass.") : DocumentsError.noFeeder.localizedDescription
                    )
                    .transition(.opacity)
                } else {
                    GlassFindingPane().transition(.opacity)
                }
            } else {
                GlassTileGrid(
                    images: documents.pages.map { ($0.thumbnail ?? $0.image).cgImage }, ratio: Self.ratio,
                    maxTile: Self.pageTileMaximum, label: { loc("Page \($0) of \($1)") },
                    ids: documents.pages.map(\.id), selection: Bindable(documents).selectedID, actions: tileActions
                )
                .transition(.opacity)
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
            // The capsule comes first in every tab, the step's text button after it (as in Photos).
            GlassStepSplitButton(
                title: loc("Scan Feeder"), isPrimary: canScanFeeder, isEnabled: documents.canEdit && canScanFeeder
            ) { scan(.feeder) }
            // Without a feeder the glass is the step's one way to scan, so it becomes the main action.
            GlassStepButton(title: loc("Scan Glass Page"), isPrimary: !canScanFeeder, isEnabled: documents.canEdit) { scan(.platen) }
        }
    }

    @ViewBuilder
    private var scanMenu: some View {
        Button(loc("Scan Feeder")) { scan(.feeder) }.disabled(!canScanFeeder)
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
        // The menu can be built after the list shrank (Delete, Clear All), with a stale index.
        if documents.pages.indices.contains(index) {
            let id = documents.pages[index].id
            Group {
                Button(loc("Rotate 90°"), systemImage: "rotate.right") { Task { await documents.rotate(id, undoManager: undoManager) } }
                Button(loc("Crop…"), systemImage: "crop") { croppingID = id }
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
    }

    private func scan(_ source: ScanInputSource) {
        self.source = source
        Task { await documents.scan(from: source) }
    }
}
