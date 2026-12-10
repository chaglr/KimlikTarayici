#if os(macOS)
import BeamScanCore
import SwiftUI

struct SelectionDeletion {
    let enabled: Bool
    let action: @MainActor () -> Void
}

/// The glass interface saves and prints from its output sheet: Save and Print open it instead.
struct OutputSheetCommand {
    let canSave: Bool
    let canPrint: Bool
    let open: @MainActor () -> Void
}

extension FocusedValues {
    @Entry var deleteSelection: SelectionDeletion?
    @Entry var outputSheet: OutputSheetCommand?
    @Entry var appState: AppState?
    @Entry var inspectorVisible: Binding<Bool>?
    @Entry var zoomRouter: ZoomRouter?
}

extension EnvironmentValues {
    /// Receives the zoom commands for the canvas the pointer was over last.
    @Entry var zoomRouter: ZoomRouter?
}

/// Routes the View menu's zoom commands to the zoomable canvas the pointer is (or was last) over.
@MainActor
@Observable
final class ZoomRouter {
    struct Target {
        let id: UUID
        let zoomIn: @MainActor () -> Void
        let zoomOut: @MainActor () -> Void
        let toggleActualSize: @MainActor () -> Void
    }

    private(set) var target: Target?

    func activate(_ target: Target) { self.target = target }

    func resign(_ id: UUID) {
        if target?.id == id { target = nil }
    }
}

/// Menu bar: File (new card, save, print), Scan (scan, cancel, mode) and View (panel, zoom).
struct AppCommands: Commands {
    @FocusedValue(\.deleteSelection) private var deleteSelection
    @FocusedValue(\.appState) private var state
    @FocusedValue(\.inspectorVisible) private var inspectorVisible
    @FocusedValue(\.zoomRouter) private var zoomRouter
    @FocusedValue(\.outputSheet) private var outputSheet

    private var isScanning: Bool { (state?.scanner.isScanning ?? true) || (state?.isImporting ?? false) }

    /// The standard edit action, to whatever has the keys (a text field, a list with `onDeleteCommand`).
    @MainActor
    private static func send(_ action: Selector) {
        NSApp.sendAction(action, to: nil, from: nil)
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Card") { state?.deck.addCard() }
                .keyboardShortcut("n")
                .disabled(isScanning || state?.scanMode != .single)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Save as PDF…") {
                if let outputSheet { outputSheet.open() } else { Task { await state?.savePDF() } }
            }
            .keyboardShortcut("s")
            .disabled(outputSheet.map { !$0.canSave } ?? (state?.canSave != true))
        }
        CommandGroup(after: .saveItem) {
            Button("From File") { state?.export.requestFiles() }
                .keyboardShortcut("i")
                .disabled(state?.scanner.isScanning != false || state?.isImporting != false)
            Button(loc("Add to Existing PDF…")) { state?.export.importRequest = .existingPDF }
                .disabled(isScanning || state?.scanMode != .documents || state?.documents.canSave != true)
            Button("Share…") { Task { await state?.prepareShare() } }
                .disabled(state?.canShare != true)
            Divider()
            Button(loc("Clear All…")) { state?.confirmsClearAll = true }
                .disabled(state?.canClearAll != true)
        }
        // The system's own group plus a Delete of ours listed "Delete" twice; this is the system group with one Delete.
        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { Self.send(#selector(NSText.cut(_:))) }.keyboardShortcut("x")
            Button("Copy") { Self.send(#selector(NSText.copy(_:))) }.keyboardShortcut("c")
            Button("Paste") { Self.send(#selector(NSText.paste(_:))) }.keyboardShortcut("v")
            if let deleteSelection, deleteSelection.enabled {
                // A card, photo or page is selected: the Delete key removes it (undoable).
                Button("Delete") { deleteSelection.action() }.keyboardShortcut(.delete, modifiers: [])
            } else {
                // No shortcut here, so Backspace in a text field still deletes one character.
                Button("Delete") { Self.send(#selector(NSText.delete(_:))) }
            }
            Button("Select All") { Self.send(#selector(NSText.selectAll(_:))) }.keyboardShortcut("a")
        }
        CommandGroup(replacing: .printItem) {
            Button("Print…") {
                if let outputSheet { outputSheet.open() } else { Task { await state?.printPage() } }
            }
            .keyboardShortcut("p")
            .disabled(outputSheet.map { !$0.canPrint } ?? (state?.canSave != true || state?.scanMode == .documents))
        }
        CommandMenu(loc("Scan")) {
            Button(scanTitle) { Task { await runScanStep() } }
                .keyboardShortcut("t")
                .disabled(!canRunScanStep)
            Button("Cancel") { state?.scanner.cancel(); state?.cancelImport() }
                .keyboardShortcut(".")
                .disabled(!isScanning)
            Divider()
            Button("ID Cards") { state?.scanMode = .single }
                .keyboardShortcut("1")
                .disabled(isScanning)
            Button("Photos") { state?.scanMode = .photos }
                .keyboardShortcut("2")
                .disabled(isScanning)
            Button("Documents") { state?.scanMode = .documents }
                .keyboardShortcut("3")
                .disabled(isScanning)
        }
        CommandGroup(before: .toolbar) {
            Button("Show/Hide Panel") {
                withAnimation(.easeInOut(duration: 0.25)) { inspectorVisible?.wrappedValue.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(inspectorVisible == nil)
            Divider()
            Button("Zoom In") { zoomRouter?.target?.zoomIn() }
                .keyboardShortcut("+")
                .disabled(zoomRouter?.target == nil)
            Button("Zoom Out") { zoomRouter?.target?.zoomOut() }
                .keyboardShortcut("-")
                .disabled(zoomRouter?.target == nil)
            Button("Actual Size / Fit") { zoomRouter?.target?.toggleActualSize() }
                .keyboardShortcut("0")
                .disabled(zoomRouter?.target == nil)
            Divider()
        }
    }

    private var scanTitle: String {
        guard let state else { return loc("Scan Next") }
        switch state.scanMode {
        case .single: return loc("Scan Next")
        case .multi: return state.batch.stepTitle
        case .photos: return loc("Scan Photos")
        case .documents: return loc("Scan Documents")
        }
    }

    private var canRunScanStep: Bool {
        guard let state, !state.isImporting else { return false }
        switch state.scanMode {
        case .single: return state.scanner.canStart
        case .multi: return state.batch.canRunStep
        case .photos: return state.photos.canScan
        case .documents: return state.documents.canEdit
        }
    }

    @MainActor
    private func runScanStep() async {
        guard let state else { return }
        switch state.scanMode {
        case .single: await state.scanNext()
        case .multi: await state.batch.runStep()
        case .photos: await state.photos.scanPhotos()
        // A scanner without an A4 feeder scans the glass, as the glass interface offers it then.
        case .documents: await state.documents.scan(from: state.connection.canScanFeeder ? .feeder : .platen)
        }
    }
}
#endif
