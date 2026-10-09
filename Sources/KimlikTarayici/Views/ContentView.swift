import KimlikCore
import SwiftUI

/// Mint-style shell: card rail on the left, top bar, the two sides of the selected card with stats underneath,
/// and the A4 output panel on the right, all on the black starfield.
struct ContentView: View {
    @Bindable var state: AppState
    @State private var showsInspector = true
    @State private var showsManualAddress = false

    var body: some View {
        HStack(spacing: 0) {
            CardRail(state: state)
            VStack(spacing: 0) {
                TopBar(state: state, showsInspector: $showsInspector, showsManualAddress: $showsManualAddress)
                if state.scanMode == .multi {
                    BatchWorkspace(state: state)
                        .transition(.opacity)
                } else {
                    singleWorkspace
                }
            }
            .frame(maxWidth: .infinity)
            .animation(.easeInOut(duration: 0.25), value: state.scanMode)
            if showsInspector {
                OutputInspector(state: state)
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
        .task {
            state.startDiscovery()
            state.startMonitoring()
            await state.refreshCapabilities()
        }
        .onChange(of: state.discovery.scanners) {
            state.adoptDiscoveredScanner()
            Task { await state.refreshCapabilities() }
        }
        .onChange(of: state.selectedScannerID) {
            if state.selectedScannerID == AppState.manualScannerID, state.manualAddress.isEmpty { showsManualAddress = true }
            Task { await state.refreshCapabilities() }
        }
        .sheet(isPresented: Binding(
            get: { state.cardAwaitingTemplate != nil },
            set: { if !$0 { state.cardAwaitingTemplate = nil } }
        )) {
            if let cardID = state.cardAwaitingTemplate {
                TemplatePickerSheet(cardID: cardID, state: state)
            }
        }
        .sheet(
            isPresented: $state.batch.showsChoice,
            onDismiss: { Task { await state.batchSheetDismissed() } },
            content: { BatchSaveSheet(state: state) }
        )
        .sheet(isPresented: $state.showsTemplateManager) {
            TemplateManagerSheet(state: state)
        }
        .sheet(isPresented: $showsManualAddress) {
            ManualAddressSheet(state: state)
        }
        .filePanels(state: state)
    }

    /// Tekli mode: the two sides of the selected card and the stats row.
    @ViewBuilder
    private var singleWorkspace: some View {
        ZStack {
            if state.pageImages.isEmpty, !state.isScanning {
                // Idle ornament behind the empty workspace, as Mint's hero ring.
                ParticleRing(progress: nil)
                    .opacity(0.22)
                    .padding(.horizontal, 30)
                    .padding(.vertical, 50)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    .transition(.opacity)
            }
            ScanWorkspace(state: state)
        }
        .animation(.easeInOut(duration: 0.4), value: state.pageImages.isEmpty)
        StatsRow(state: state)
    }
}

/// Mint's bottom stats: big thin numbers with spaced captions, and what comes next on the right.
private struct StatsRow: View {
    let state: AppState

    private var neededSides: Int { state.cards.map(\.sides.count).reduce(0, +) }

    private var nextText: String {
        guard let step = state.nextStep else { return loc("Sayfa tamam") }
        return "\(step.card.name) – \(step.side.inlineTitle)"
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 36) {
            StatColumn(value: "\(state.cards.count)", caption: loc("kart sayfada"))
            StatColumn(value: "\(state.pageImages.count)/\(neededSides)", caption: loc("yüz tarandı"))
            StatColumn(value: "\(state.dpi)", caption: "dpi")
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Text("SIRADAKİ").themeLabel()
                Text(nextText)
                    .font(.system(size: 15, weight: .light))
                    .foregroundStyle(state.nextStep == nil ? Theme.accent : Theme.textPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 4)
        .padding(.bottom, 14)
        .animation(.default, value: state.pageImages.count)
    }
}

private struct ManualAddressSheet: View {
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tarayıcı").themeLabel()
            Text("Tarayıcının IP adresi").font(.system(size: 22, weight: .light))
            TextField("192.168.1.20", text: $state.manualAddress)
                .themeField()
                .onSubmit(done)
            Text("Port yazılmazsa 8080 kullanılır.").font(.caption).foregroundStyle(Theme.textSecondary)
            HStack {
                Spacer()
                Button("Tamam", action: done)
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

    private func done() {
        Task { await state.refreshCapabilities() }
        dismiss()
    }
}
