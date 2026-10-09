import AppKit
import KimlikCore
import SwiftUI

/// Main window: card sidebar on the left, top bar, the two sides of the selected card with a summary
/// underneath, and the A4 output panel on the right, on the system window background.
struct ContentView: View {
    @Environment(AppState.self) private var state
    @State private var showsInspector = true
    @State private var zoomRouter = ZoomRouter()

    var body: some View {
        HStack(spacing: 0) {
            if state.scanMode.usesCards { CardRail() }
            VStack(spacing: 0) {
                TopBar(showsInspector: $showsInspector)
                switch state.scanMode {
                case .documents:
                    DocumentsWorkspace()
                        .transition(.opacity)
                case .multi:
                    BatchWorkspace()
                        .transition(.opacity)
                case .photos:
                    PhotosWorkspace()
                        .transition(.opacity)
                case .single:
                    singleWorkspace
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: state.scanMode)
            if showsInspector, state.scanMode.usesCards {
                OutputInspector()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .tint(Theme.accent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("ID Scanner")
        .navigationSubtitle(ScannerSummary.text(for: state))
        .frame(minWidth: 980, minHeight: 560)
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

/// "HP OfficeJet · 300 dpi · Renkli" – the scanner choice in one line.
enum ScannerSummary {
    @MainActor
    static func text(for state: AppState) -> String {
        "\(state.connection.scannerName) · \(state.settings.dpi) dpi · \(state.settings.color.title)"
    }
}
