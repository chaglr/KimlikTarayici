import KimlikCore
import SwiftUI

extension FocusedValues {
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

/// Menu bar: File (new card, save, print), Tarama (scan, cancel, mode) and View (panel, zoom).
struct AppCommands: Commands {
    @FocusedValue(\.appState) private var state
    @FocusedValue(\.inspectorVisible) private var inspectorVisible
    @FocusedValue(\.zoomRouter) private var zoomRouter

    private var isScanning: Bool { state?.scanner.isScanning ?? true }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("Yeni Kart") { state?.deck.addCard() }
                .keyboardShortcut("n")
                .disabled(isScanning || state?.scanMode != .single)
        }
        CommandGroup(replacing: .saveItem) {
            Button("PDF olarak Kaydet…") { Task { await state?.savePDF() } }
                .keyboardShortcut("s")
                .disabled(state?.canSave != true)
        }
        CommandGroup(replacing: .printItem) {
            Button("Yazdır…") { Task { await state?.printPage() } }
                .keyboardShortcut("p")
                .disabled(state?.canSave != true)
        }
        CommandMenu(loc("Tarama")) {
            Button(scanTitle) { Task { await runScanStep() } }
                .keyboardShortcut("t")
                .disabled(!canRunScanStep)
            Button("İptal") { state?.scanner.cancel() }
                .keyboardShortcut(".")
                .disabled(!isScanning)
            Divider()
            Button("Tekli") { state?.scanMode = .single }
                .keyboardShortcut("1")
                .disabled(isScanning)
            Button("Çoklu") { state?.scanMode = .multi }
                .keyboardShortcut("2")
                .disabled(isScanning)
        }
        CommandGroup(before: .toolbar) {
            Button("Paneli Göster/Gizle") {
                withAnimation(.easeInOut(duration: 0.25)) { inspectorVisible?.wrappedValue.toggle() }
            }
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(inspectorVisible == nil)
            Divider()
            Button("Yakınlaştır") { zoomRouter?.target?.zoomIn() }
                .keyboardShortcut("+")
                .disabled(zoomRouter?.target == nil)
            Button("Uzaklaştır") { zoomRouter?.target?.zoomOut() }
                .keyboardShortcut("-")
                .disabled(zoomRouter?.target == nil)
            Button("Gerçek Boyut / Sığdır") { zoomRouter?.target?.toggleActualSize() }
                .keyboardShortcut("0")
                .disabled(zoomRouter?.target == nil)
            Divider()
        }
    }

    private var scanTitle: String {
        guard let state else { return loc("Sıradakini Tara") }
        return state.scanMode == .multi ? state.batch.stepTitle : loc("Sıradakini Tara")
    }

    private var canRunScanStep: Bool {
        guard let state else { return false }
        return state.scanMode == .multi ? state.batch.canRunStep : state.scanner.canStart
    }

    @MainActor
    private func runScanStep() async {
        guard let state else { return }
        if state.scanMode == .multi { await state.batch.runStep() } else { await state.scanNext() }
    }
}
