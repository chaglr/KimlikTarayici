import KimlikCore
import SwiftUI

/// Mint's minimal top bar: scanner menu and status on the left, the lime scan action in the middle,
/// small icon buttons on the right.
struct TopBar: View {
    @Bindable var state: AppState
    @Binding var showsInspector: Bool
    @Binding var showsManualAddress: Bool

    var body: some View {
        HStack(spacing: 10) {
            ScannerMenu(state: state, showsManualAddress: $showsManualAddress)
            PrinterStatusButton(state: state)
            ThemeSegmented(selection: $state.scanMode, options: ScanMode.allCases) { $0.title }
                .frame(width: 130)
                .disabled(state.isScanning)
                .help("Tekli: kartları tek tek tarar. Çoklu: camdaki tüm kartları birlikte tarar.")
            Spacer(minLength: 12)
            mainAction
                .buttonStyle(.pillProminent)
                .keyboardShortcut("t")
            .layoutPriority(1)
            Spacer(minLength: 12)
            HStack(spacing: 2) {
                Button("PDF Kaydet", systemImage: "square.and.arrow.down") { Task { await state.savePDF() } }
                    .keyboardShortcut("s")
                    .disabled(!state.canSave)
                    .help("A4 PDF olarak kaydet (⌘S)")
                Button("Yazdır", systemImage: "printer") { Task { await state.printPage() } }
                    .keyboardShortcut("p")
                    .disabled(!state.canSave)
                    .help(loc("Gerçek boyutta, \(AppState.fullScale) ölçekle yazdır (⌘P)"))
            }
            .buttonStyle(.themeIcon)
            Button("Önizleme", systemImage: "sidebar.right") {
                withAnimation(.easeInOut(duration: 0.25)) { showsInspector.toggle() }
            }
            .buttonStyle(.themeIcon(active: showsInspector))
            .help("A4 önizleme panelini göster/gizle")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// ⌘T: the next missing side in Tekli mode, the current batch step in Çoklu mode.
    @ViewBuilder
    private var mainAction: some View {
        if state.scanMode == .multi {
            Button {
                Task { await state.runBatchStep() }
            } label: {
                Label(state.batchStepTitle, systemImage: state.isScanning ? "hourglass" : "square.stack.3d.down.right")
                    .lineLimit(1)
            }
            .disabled(!state.canRunBatchStep)
            .help("⌘T – çoklu taramanın sıradaki adımı")
        } else {
            Button {
                Task { await state.scanNext() }
            } label: {
                Label(state.nextStepTitle, systemImage: state.isScanning ? "hourglass" : "scanner")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .disabled(!state.canStartScan)
            .help("⌘T – sıradaki eksik yüzü tarar")
        }
    }
}

/// One compact menu for scanner, resolution and colour, labelled with the current choice
/// (this line replaces the window subtitle, which the hidden title bar no longer shows).
struct ScannerMenu: View {
    @Bindable var state: AppState
    @Binding var showsManualAddress: Bool

    var body: some View {
        Menu {
            Picker("Tarayıcı", selection: $state.selectedScannerID) {
                ForEach(state.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                Text("IP adresi ile…").tag(Optional(AppState.manualScannerID))
            }
            .pickerStyle(.inline)
            if state.selectedScannerID == AppState.manualScannerID {
                Button("IP adresini değiştir…") { showsManualAddress = true }
            }
            Divider()
            Picker("Çözünürlük", selection: $state.dpi) {
                ForEach(state.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
            }
            Picker("Renk", selection: $state.color) {
                ForEach(ScanColor.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "scanner")
                Text(ScannerSummary.text(for: state)).lineLimit(1)
            }
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(maxWidth: 230)
        .fixedSize(horizontal: false, vertical: true)
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(Theme.textPrimary)
        .themeOutlineCapsule()
        .disabled(state.isScanning)
        .help("Tarayıcı, çözünürlük ve renk")
    }
}

/// "HP OfficeJet · 300 dpi · Renkli" – the scanner choice in one line.
enum ScannerSummary {
    @MainActor
    static func scannerName(for state: AppState) -> String {
        if state.selectedScannerID == AppState.manualScannerID {
            return state.manualAddress.isEmpty ? loc("IP adresi girilmedi") : state.manualAddress
        }
        let found = state.discovery.scanners.first { $0.id == state.selectedScannerID }?.name
        return found.map { $0.components(separatedBy: " [").first ?? $0 } ?? loc("Tarayıcı aranıyor…")
    }

    @MainActor
    static func text(for state: AppState) -> String {
        "\(scannerName(for: state)) · \(state.dpi) dpi · \(state.color.title)"
    }
}
