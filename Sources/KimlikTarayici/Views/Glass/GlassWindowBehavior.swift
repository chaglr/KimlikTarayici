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
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @State private var zoomRouter = ZoomRouter()
    #endif

    func body(content: Content) -> some View {
        menuValues(content)
            .onReceive(NotificationCenter.default.publisher(for: Platform.willTerminate)) { _ in
                cancelScanBeforeQuit()
                PrivateTemp.removeAll()
            }
            .onReceive(NotificationCenter.default.publisher(for: Platform.didResignActive)) { _ in
                state.connection.printer.isInactive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: Platform.didBecomeActive)) { _ in
                state.connection.printer.isInactive = false
            }
            #if os(iOS)
            // Only the background: Control Center or a call banner make the app inactive and must not stop a scan.
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { state.scanner.cancelForBackground() }
            }
            #endif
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
                if let refusal = AppState.dropRefusal(urls, acceptsDrops: state.acceptsDrops) {
                    // The glass window shows the warning line, not the status line, while idle.
                    state.board.warning = refusal
                    return false
                }
                state.startImport(urls.filter(InputFileTypes.accepts))
                return true
            } isTargeted: { isDropTargeted = $0 }
            .overlay {
                // The system's own empty-state view says where a dropped file goes.
                if isDropTargeted, state.acceptsDrops {
                    ContentUnavailableView("From File", systemImage: "square.and.arrow.down")
                        .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(GlassMetrics.margin)
                        .allowsHitTesting(false)
                }
            }
            .background(SharingPresenter(urls: Bindable(state).shareURLs))
            .modifier(ClearAllConfirmation())
    }

    /// What the Mac's menu commands read from the focused scene; iOS has no menu bar.
    @ViewBuilder
    private func menuValues(_ content: Content) -> some View {
        #if os(macOS)
        content
            .environment(\.zoomRouter, zoomRouter)
            .focusedSceneValue(\.appState, state)
            .focusedSceneValue(\.zoomRouter, zoomRouter)
            .focusedSceneValue(\.deleteSelection, SelectionDeletion(
                enabled: state.canDeleteSelection,
                action: { state.deleteSelection(undoManager: undoManager) }
            ))
        #else
        content
        #endif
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

/// Confirms "Clear All" (File menu, or the step button's menu in the glass interface) before anything is removed.
struct ClearAllConfirmation: ViewModifier {
    @Environment(AppState.self) private var state
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        let title = Text(verbatim: loc("Clear all scans?"))
        #if os(macOS)
        content.confirmationDialog(title, isPresented: Bindable(state).confirmsClearAll) { actions } message: { message }
        #else
        // Opened from a menu, a confirmation dialog is a popover on iPhone, which drops its title and Cancel.
        content.alert(title, isPresented: Bindable(state).confirmsClearAll) { actions } message: { message }
        #endif
    }

    @ViewBuilder private var actions: some View {
        Button(loc("Clear All"), role: .destructive) { state.clearAll(undoManager: undoManager) }
        Button("Cancel", role: .cancel) {}
    }

    private var message: Text {
        Text(verbatim: loc(
            "All ID cards, photos and document pages are removed, and the app’s temporary files are deleted. This cannot be undone."
        ))
    }
}
