import AppKit
import KimlikCore
import SwiftUI

/// Main window: card sidebar on the left, top bar, the two sides of the selected card with a summary
/// underneath, and the A4 output panel on the right, on the system window background.
struct ContentView: View {
    @Environment(AppState.self) private var state
    @Environment(GuideState.self) private var guide
    @AppStorage("hasShownFirstRunGuide") private var hasShownGuide = false
    @Environment(\.undoManager) private var undoManager
    @State private var isDropTargeted = false
    @State private var showsInspector = true
    /// The card list on the left; remembered between launches, and hidden for more room.
    @AppStorage("showsCardList") private var showsCardList = true
    /// The A4 panel over the content, used when the window is too narrow for it as a column.
    @State private var showsInspectorOverlay = false
    @State private var windowWidth: CGFloat = 0
    @State private var zoomRouter = ZoomRouter()
    /// Drives the window's opening motion: the content settles in from slightly small and transparent.
    @State private var hasAppeared = false
    /// Direction of the last mode change: a later segment slides in from the right, an earlier one from the left.
    @State private var modeMovesForward = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Below this width the A4 panel no longer fits as a column next to the card rail and the workspace.
    private static let inspectorBreakpoint: CGFloat = 1120
    private static let minimumWidth: CGFloat = 760
    /// Keeps the overlaid panel below the top bar.
    private static let overlayTopInset: CGFloat = 56

    private var hasRoomForInspector: Bool { windowWidth == 0 || windowWidth >= Self.inspectorBreakpoint }

    /// The panel button shows and hides the column, or in a narrow window the overlay.
    private var inspectorToggle: Binding<Bool> {
        hasRoomForInspector ? $showsInspector : $showsInspectorOverlay
    }

    var body: some View {
        VStack(spacing: 0) {
            // One header across the window: both column toggles stay at the same place whatever is open.
            TopBar(showsInspector: inspectorToggle, showsCardList: $showsCardList)
            HStack(spacing: 0) {
                if state.scanMode.usesCards, showsCardList {
                    CardRail()
                        .transition(.move(edge: .leading).combined(with: .opacity))
                    Divider()
                }
                modeWorkspace
                    .id(state.scanMode)
                    .transition(modeTransition)
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .clipped()
                if showsInspector, hasRoomForInspector, state.scanMode.usesCards {
                    Divider()
                    OutputInspector()
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        }
        // Both side panels slide with the same spring, so opening or closing either one reads the same.
        .onChange(of: state.scanMode) { old, new in
            let modes = ScanMode.pickerModes
            let oldIndex = modes.firstIndex(of: old == .multi ? .single : old) ?? 0
            let newIndex = modes.firstIndex(of: new == .multi ? .single : new) ?? 0
            modeMovesForward = newIndex >= oldIndex
        }
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: state.scanMode)
        // Columns open and close with the same spring, and the whole window content moves with them.
        .animation(.smooth(duration: 0.3), value: showsCardList)
        .animation(.smooth(duration: 0.3), value: showsInspector)
        .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.97)
        .opacity(hasAppeared || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: hasAppeared)
        .onAppear { hasAppeared = true }
        .overlay(alignment: .trailing) {
            if showsInspectorOverlay, !hasRoomForInspector, state.scanMode.usesCards {
                OutputInspector()
                    .background(Theme.background)
                    .shadow(radius: 12)
                    .padding(.top, Self.overlayTopInset)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        // Measure the space the window offers, not the content: a too-wide row must not keep the panel open.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            GeometryReader { proxy in
                Color.clear.onChange(of: proxy.size.width, initial: true) { _, width in windowWidth = width }
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .tint(Theme.accent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Beam Scan")
        .frame(minWidth: Self.minimumWidth, minHeight: 560)
        .environment(\.zoomRouter, zoomRouter)
        .focusedSceneValue(\.appState, state)
        .focusedSceneValue(\.inspectorVisible, $showsInspector)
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
        .sheet(isPresented: Binding(
            get: { state.deck.cardAwaitingTemplate != nil },
            set: { if !$0 { state.deck.cardAwaitingTemplate = nil } }
        )) {
            if let cardID = state.deck.cardAwaitingTemplate {
                TemplatePickerSheet(cardID: cardID)
            }
        }
        .sheet(
            isPresented: Bindable(state.batch).session.showsChoice,
            onDismiss: { Task { await state.batch.sheetDismissed() } },
            content: { BatchSaveSheet() }
        )
        .disabled(state.isImporting)
        .filePanels()
        .dropDestination(for: URL.self) { urls, _ in
            let accepted = urls.filter(InputFileTypes.accepts)
            guard !accepted.isEmpty, !state.scanner.isScanning, !state.isImporting else { return false }
            Task { await state.importDroppedFiles(accepted) }
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        .focusedSceneValue(\.deleteSelection, SelectionDeletion(
            enabled: state.canDeleteSelection,
            action: { state.deleteSelection(undoManager: undoManager) }
        ))
        .background(SharingPresenter(urls: Bindable(state).shareURLs))
    }

    /// One keyed container replaces the entire workspace without overlapping outgoing content.
    @ViewBuilder
    /// Slides the outgoing mode out and the incoming one in, from the side its segment is on.
    private var modeTransition: AnyTransition {
        let inEdge: Edge = modeMovesForward ? .trailing : .leading
        let outEdge: Edge = modeMovesForward ? .leading : .trailing
        return .asymmetric(
            insertion: .move(edge: inEdge).combined(with: .opacity),
            removal: .move(edge: outEdge).combined(with: .opacity)
        )
    }

    private var modeWorkspace: some View {
        VStack(spacing: 0) {
            switch state.scanMode {
            case .documents: DocumentsWorkspace()
            case .multi: BatchWorkspace()
            case .photos: PhotosWorkspace()
            case .single: singleWorkspace
            }
        }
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

    /// Single mode: the two sides of the selected card and the stats row.
    @ViewBuilder
    private var singleWorkspace: some View {
        ScanWorkspace()
        SummaryRow(deck: state.deck, settings: state.settings)
    }
}

/// Compact page summary under the workspace: "1 card · 0/2 sides scanned · 600 dpi" with a small progress bar.
private struct SummaryRow: View {
    let deck: CardDeck
    let settings: OutputSettings

    private var neededSides: Int { deck.cards.map(\.sides.count).reduce(0, +) }
    private var text: String {
        [
            loc("\(deck.cards.count) cards"),
            "\(deck.pageImages.count)/\(neededSides) " + loc("sides scanned"),
            "\(settings.dpi) dpi"
        ].joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView(value: Double(deck.pageImages.count), total: Double(max(neededSides, 1)))
                .progressViewStyle(.linear)
                .tint(Theme.accent)
                .frame(width: 56)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .animation(.default, value: deck.pageImages.count)
    }
}
