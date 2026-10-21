import AppKit
import KimlikCore
import SwiftUI

/// Main window: card sidebar on the left, the window toolbar, the two sides of the selected card with a summary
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
    @State private var zoomRouter = ZoomRouter()
    /// Drives the window's opening motion: the content settles in from slightly small and transparent.
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let minimumWidth: CGFloat = 760

    var body: some View {
        HStack(spacing: 0) {
            // The divider travels with its panel; on its own it popped in and out of place.
            if state.scanMode.usesCards, showsCardList {
                HStack(spacing: 0) {
                    CardRail()
                    Divider()
                }
                .transition(.move(edge: .leading))
            }
            modeWorkspace
                .id(state.scanMode)
                .transition(modeTransition)
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            if state.scanMode.usesCards { a4Panel }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: state.scanMode)
        // The card list slides with the same spring as the mode change.
        .animation(.smooth(duration: 0.3), value: showsCardList)
        .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.97)
        .opacity(hasAppeared || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: hasAppeared)
        .onAppear { hasAppeared = true }
        // After the animations above: the toolbar must not animate when a panel opens or closes.
        .toolbar { MainToolbar(showsInspector: $showsInspector, showsCardList: $showsCardList) }
        .toolbar(removing: .title)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
            state.startImport(accepted)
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

    /// A short cross-fade. Sliding both modes at once left two half-transparent screens on top of each other.
    private var modeTransition: AnyTransition { .opacity }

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

    /// The A4 panel. It stays in the view tree and only its width animates: inserting and removing it rebuilt
    /// the toolbar (every item blinked), and the system `.inspector` broke the safe area under the toolbar.
    private var a4Panel: some View {
        HStack(spacing: 0) {
            Divider()
            OutputInspector().frame(width: 280)
        }
        .frame(width: showsInspector ? 281 : 0, alignment: .leading)
        .clipped()
        .allowsHitTesting(showsInspector)
        .accessibilityHidden(!showsInspector)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: showsInspector)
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
