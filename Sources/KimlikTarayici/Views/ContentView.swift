import AppKit
import KimlikCore
import SwiftUI

/// Mint-style shell: card rail on the left, top bar, the two sides of the selected card with stats underneath,
/// and the A4 output panel on the right, all on the black starfield.
struct ContentView: View {
    @Environment(AppState.self) private var state
    @State private var showsInspector = true
    @State private var zoomRouter = ZoomRouter()

    var body: some View {
        HStack(spacing: 0) {
            CardRail()
            VStack(spacing: 0) {
                TopBar(showsInspector: $showsInspector)
                if state.scanMode == .multi {
                    BatchWorkspace()
                        .transition(.opacity)
                } else {
                    singleWorkspace
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: state.scanMode)
            if showsInspector {
                OutputInspector()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .tint(Theme.accent)
        .background { StarfieldBackground() }
        .preferredColorScheme(.dark)
        .navigationTitle("ID Scanner")
        .navigationSubtitle(ScannerSummary.text(for: state))
        .frame(minWidth: 900, minHeight: 560)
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
        .task { state.connection.start() }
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
        .filePanels()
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
        ZStack {
            if state.deck.pageImages.isEmpty, !state.scanner.isScanning {
                // Idle ornament behind the empty workspace, as Mint's hero ring.
                ParticleRing(progress: nil)
                    .opacity(0.22)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 50)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            ScanWorkspace()
        }
        .animation(.easeInOut(duration: 0.4), value: state.deck.pageImages.isEmpty)
        StatsRow(deck: state.deck, settings: state.settings)
    }
}

/// Mint's bottom stats: big thin numbers with spaced captions.
private struct StatsRow: View {
    let deck: CardDeck
    let settings: OutputSettings

    private var neededSides: Int { deck.cards.map(\.sides.count).reduce(0, +) }

    var body: some View {
        HStack(alignment: .bottom, spacing: 36) {
            StatColumn(value: "\(deck.cards.count)", caption: loc("cards on page"))
            StatColumn(value: "\(deck.pageImages.count)/\(neededSides)", caption: loc("sides scanned"))
            StatColumn(value: "\(settings.dpi)", caption: "dpi")
            Spacer(minLength: 12)
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .animation(.default, value: deck.pageImages.count)
    }
}

/// "HP OfficeJet · 300 dpi · Renkli" – the scanner choice in one line.
enum ScannerSummary {
    @MainActor
    static func text(for state: AppState) -> String {
        "\(state.connection.scannerName) · \(state.settings.dpi) dpi · \(state.settings.color.title)"
    }
}
