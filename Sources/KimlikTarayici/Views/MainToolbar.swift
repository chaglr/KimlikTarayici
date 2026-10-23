#if os(macOS)
import KimlikCore
import SwiftUI

/// The window toolbar: list toggle and new card on the left, the mode switch in the centre, then the one
/// prominent scan action, the status items, the output tools and the panel toggle. The system lays the items
/// out as Liquid Glass and moves what does not fit into the overflow menu.
struct MainToolbar: ToolbarContent {
    @Environment(AppState.self) private var state
    @Binding var showsInspector: Bool
    @Binding var showsCardList: Bool

    var body: some ToolbarContent {
        // The same items in every mode, so the bar does not change shape when the mode does; the ones that
        // only mean something with cards are disabled elsewhere.
        ToolbarItemGroup(placement: .navigation) {
            Button("Card list", systemImage: "sidebar.left") { showsCardList.toggle() }
                .keyboardShortcut("s", modifiers: [.command, .control])
                .help("Show/hide the card list (⌃⌘S)")
                .disabled(!state.scanMode.usesCards)
            Button("New Card", systemImage: "plus") { state.deck.addCard() }
                .help(loc("New Card") + " (⌘N)")
                .disabled(state.scanner.isScanning || !state.scanMode.usesCards)
        }
        ToolbarItem(placement: .principal) {
            Picker("Mode", selection: Binding(
                get: { state.scanMode == .multi ? .single : state.scanMode },
                set: { state.scanMode = $0 }
            )) {
                ForEach(ScanMode.pickerModes) { Text(verbatim: $0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .disabled(state.scanner.isScanning)
        }
        ToolbarItem(placement: .primaryAction) {
            mainAction
                .labelStyle(.titleAndIcon)
                .buttonStyle(.borderedProminent)
                .tint(Theme.primaryGlass)
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            ScannerStatusControl(connection: state.connection)
            IntelligenceIndicator()
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItemGroup(placement: .primaryAction) {
            Button("From File", systemImage: "square.and.arrow.down") { state.export.requestFiles() }
                .disabled(state.scanner.isScanning || state.isImporting)
                .help("Import from an image or PDF file")
            Button("Share…", systemImage: "square.and.arrow.up") {
                Task { await state.prepareShare() }
            }
            .disabled(!state.canShare)
        }
        ToolbarSpacer(.fixed, placement: .primaryAction)
        ToolbarItem(placement: .primaryAction) {
            InspectorToggleButton(isOn: $showsInspector, isAvailable: state.scanMode.usesCards)
        }
    }

    /// ⌘T (Scan menu): the next missing side in Single mode, the current batch step in Batch mode.
    @ViewBuilder
    private var mainAction: some View {
        switch state.scanMode {
        case .documents:
            Button(loc("Scan"), systemImage: "doc.on.doc") { Task { await state.documents.scan() } }
                .disabled(!state.documents.canEdit)
        case .multi:
            Button(state.batch.stepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "square.stack.3d.down.right") {
                Task { await state.batch.runStep() }
            }
            .disabled(!state.batch.canRunStep)
            .help("⌘T – next step of the batch scan")
        case .photos:
            Button(loc("Scan"), systemImage: state.scanner.isScanning ? "hourglass" : "photo.on.rectangle.angled") {
                Task { await state.photos.scanPhotos() }
            }
            .disabled(!state.photos.canScan)
            .help("⌘T – scans every photo on the glass at the highest resolution")
        case .single:
            // A complete page starts a new card: the label must say so, not "Scan".
            Button {
                Task { await state.scanNext() }
            } label: {
                if state.deck.nextStep == nil {
                    Label(loc("New Card"), systemImage: "plus")
                } else {
                    Label(loc("Scan"), systemImage: state.scanner.isScanning ? "hourglass" : "scanner")
                }
            }
            .disabled(!state.scanner.canStart)
            .help(state.deck.nextStepTitle + " (⌘T)")
        }
    }
}

/// The panel toggle reads the panel state in its own body. Read in `MainToolbar`, a change of state made the
/// whole toolbar rebuild, and every item blurred and relaid out each time the panel opened or closed.
private struct InspectorToggleButton: View {
    @Binding var isOn: Bool
    let isAvailable: Bool

    var body: some View {
        Button("Preview", systemImage: "sidebar.right") { isOn.toggle() }
            .disabled(!isAvailable)
            .accessibilityAddTraits(isOn ? .isSelected : [])
            .help("Show/hide the A4 preview panel (⌥⌘I)")
    }
}
#endif
