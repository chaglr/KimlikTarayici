import AppKit
import KimlikCore
import SwiftUI

/// What the window does besides drawing: lifecycle, the guide, file panels, the drop target, sharing, and the scene
/// values the menu commands read. It mirrors `ContentView` on purpose, as a separate copy, so the classic interface
/// stays untouched; fold the two together when the classic one is retired. The batch save sheets are left out: the
/// glass interface saves a batch as one PDF and offers the options in its output sheet.
struct GlassWindowBehavior: ViewModifier {
    @Environment(AppState.self) private var state
    @Environment(GuideState.self) private var guide
    @AppStorage("hasShownFirstRunGuide") private var hasShownGuide = false
    @Environment(\.undoManager) private var undoManager
    @State private var isDropTargeted = false
    @State private var zoomRouter = ZoomRouter()

    func body(content: Content) -> some View {
        content
            .environment(\.zoomRouter, zoomRouter)
            .focusedSceneValue(\.appState, state)
            .focusedSceneValue(\.zoomRouter, zoomRouter)
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                cancelScanBeforeQuit()
                PrivateTemp.removeAll()
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
                state.connection.printer.isInactive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                state.connection.printer.isInactive = false
            }
            .task {
                if !hasShownGuide {
                    guide.isPresented = true
                    hasShownGuide = true
                }
                state.connection.start()
            }
            .sheet(isPresented: Bindable(guide).isPresented) { GuideView() }
            .task(id: state.connection.refreshKey) { await state.refreshCapabilities() }
            .onChange(of: state.connection.discovery.scanners) {
                state.connection.adoptDiscoveredScanner()
            }
            .disabled(state.isImporting)
            .filePanels()
            .dropDestination(for: URL.self) { urls, _ in
                let accepted = urls.filter(InputFileTypes.accepts)
                guard !accepted.isEmpty, !state.scanner.isScanning, !state.isImporting else { return false }
                state.startImport(accepted)
                return true
            } isTargeted: { isDropTargeted = $0 }
            .overlay {
                // The system's own empty-state view says where a dropped file goes.
                if isDropTargeted {
                    ContentUnavailableView("From File", systemImage: "square.and.arrow.down")
                        .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(GlassMetrics.margin)
                        .allowsHitTesting(false)
                }
            }
            .focusedSceneValue(\.deleteSelection, SelectionDeletion(
                enabled: state.canDeleteSelection,
                action: { state.deleteSelection(undoManager: undoManager) }
            ))
            .background(SharingPresenter(urls: Bindable(state).shareURLs))
    }

    /// Quitting during a scan: cancel it and give the scanner up to a second to delete the job.
    private func cancelScanBeforeQuit() {
        guard state.scanner.isScanning else { return }
        state.scanner.cancel()
        let deadline = Date.now.addingTimeInterval(1)
        while state.scanner.isScanning, Date.now < deadline {
            RunLoop.current.run(mode: .default, before: Date.now.addingTimeInterval(0.02))
        }
    }
}
