import KimlikCore
import SwiftUI

/// Mint-style shell: card rail on the left, top bar, the two sides of the selected card with stats underneath,
/// and the A4 output panel on the right, all on the black starfield.
struct ContentView: View {
    @Environment(AppState.self) private var state
    @State private var showsInspector = true
    @State private var showsManualAddress = false

    var body: some View {
        HStack(spacing: 0) {
            CardRail()
            VStack(spacing: 0) {
                TopBar(showsInspector: $showsInspector, showsManualAddress: $showsManualAddress)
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
        .navigationTitle("Kimlik Tarayıcı")
        .navigationSubtitle(ScannerSummary.text(for: state))
        .frame(minWidth: 900, minHeight: 560)
        .task { state.connection.start() }
        .task(id: state.connection.refreshKey) { await state.refreshCapabilities() }
        .onChange(of: state.connection.discovery.scanners) {
            state.connection.adoptDiscoveredScanner()
        }
        .onChange(of: state.connection.selectedScannerID) {
            if state.connection.isManual, state.connection.manualAddress.isEmpty { showsManualAddress = true }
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
        .sheet(isPresented: Bindable(state).showsTemplateManager) {
            TemplateManagerSheet()
        }
        .sheet(isPresented: $showsManualAddress) {
            ManualAddressSheet()
        }
        .filePanels()
    }

    /// Tekli mode: the two sides of the selected card and the stats row.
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

/// Mint's bottom stats: big thin numbers with spaced captions, and what comes next on the right.
private struct StatsRow: View {
    let deck: CardDeck
    let settings: OutputSettings

    private var neededSides: Int { deck.cards.map(\.sides.count).reduce(0, +) }

    private var nextText: String {
        guard let step = deck.nextStep else { return loc("Sayfa tamam") }
        return "\(step.card.name) – \(step.side.inlineTitle)"
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 36) {
            StatColumn(value: "\(deck.cards.count)", caption: loc("kart sayfada"))
            StatColumn(value: "\(deck.pageImages.count)/\(neededSides)", caption: loc("yüz tarandı"))
            StatColumn(value: "\(settings.dpi)", caption: "dpi")
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Text("SIRADAKİ").themeLabel()
                Text(nextText)
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(deck.nextStep == nil ? Theme.accent : Theme.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .animation(.default, value: deck.pageImages.count)
    }
}

private struct ManualAddressSheet: View {
    @Environment(AppState.self) private var state
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tarayıcı").themeLabel()
            Text("Tarayıcının IP adresi").font(.system(size: 22, weight: .light))
            ManualAddressField(connection: state.connection, onCommit: dismiss.callAsFunction)
            Text("Port yazılmazsa 8080 kullanılır.").font(.caption).foregroundStyle(Theme.textSecondary)
            HStack {
                Spacer()
                Button("Tamam") { dismiss() }
                    .buttonStyle(.pillProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 340)
        .foregroundStyle(Theme.textPrimary)
        .tint(Theme.accent)
        .presentationBackground(Theme.background)
        .preferredColorScheme(.dark)
    }

}
