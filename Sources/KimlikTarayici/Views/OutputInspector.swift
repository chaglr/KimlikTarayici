import KimlikCore
import SwiftUI

/// The A4 page as it will be saved or printed and the page settings, on dark Mint panels.
/// The settings scroll; Save and Print stay pinned at the bottom so they are never cut off.
struct OutputInspector: View {
    @Bindable var state: AppState
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PanelSection(title: loc("A4 sayfa")) {
                        PageSetPreview(pages: state.previewPages)
                            .frame(maxHeight: 170)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4)
                    }
                    scannerSection
                    pageSection
                }
                .padding(16)
            }
            .scrollIndicators(.automatic)
            Rectangle().fill(Theme.surfaceStroke).frame(height: 1)
            actions
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity)
        .background(Color.white.opacity(0.02))
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.surfaceStroke).frame(width: 1)
        }
    }

    private var scannerSection: some View {
        PanelSection(title: loc("Tarayıcı")) {
            SettingRow(title: loc("Durum")) {
                HStack(spacing: 6) {
                    StatusDot(health: state.printer.health)
                    Text(state.printer.health.title)
                }
            }
            SettingRow(title: loc("Adres")) {
                HStack(spacing: 4) {
                    Text(state.printer.host ?? "–").textSelection(.enabled).lineLimit(1)
                    Button("Web sayfasını aç", systemImage: "safari") { state.printer.webPage.map { openURL($0) } }
                        .buttonStyle(.themeIcon)
                        .disabled(state.printer.webPage == nil)
                        .help("Yazıcının kendi web sayfasını tarayıcıda aç")
                }
            }
            Group {
                SettingRow(title: loc("Cihaz")) {
                    Picker("Cihaz", selection: $state.selectedScannerID) {
                        ForEach(state.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                        Text("IP adresi ile…").tag(Optional(AppState.manualScannerID))
                    }
                    .frame(maxWidth: 150)
                }
                if state.selectedScannerID == AppState.manualScannerID {
                    TextField("IP adresi", text: $state.manualAddress, prompt: Text("192.168.1.20"))
                        .themeField()
                        .onSubmit { Task { await state.refreshCapabilities() } }
                }
                SettingRow(title: loc("Çözünürlük")) {
                    Picker("Çözünürlük", selection: $state.dpi) {
                        ForEach(state.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
                    }
                }
                ThemeSegmented(selection: $state.color, options: ScanColor.allCases) { $0.title }
            }
            .disabled(state.isScanning)
        }
    }

    private var pageSection: some View {
        PanelSection(title: loc("Sayfa")) {
            SettingRow(title: loc("Yerleşim")) {
                Picker("Yerleşim", selection: $state.arrangement) {
                    ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
                }
            }
            SettingRow(title: loc("Boyut")) {
                Picker("Boyut", selection: $state.sizeMode) {
                    ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
                }
            }
            SettingRow(title: loc("Dosya")) {
                Picker("Dosya", selection: $state.fileSizeLimit) {
                    ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
                }
            }
        }
    }

    private var actions: some View {
        VStack(spacing: 8) {
            Button {
                Task { await state.savePDF() }
            } label: {
                Label("A4 PDF Kaydet…", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pillProminent)
            .disabled(!state.canSave)
            Button {
                Task { await state.printPage() }
            } label: {
                Label(loc("Yazdır (\(AppState.fullScale))…"), systemImage: "printer").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill)
            .disabled(!state.canSave)
        }
        .padding(16)
    }
}

/// Spaced caption above a dark surface holding the section's rows.
private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).themeLabel()
            VStack(alignment: .leading, spacing: 10) {
                content
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeSurface(cornerRadius: 14)
        }
    }
}

/// Secondary title on the left, control on the right; menu pickers drop their own label.
private struct SettingRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            content
                .labelsHidden()
                .pickerStyle(.menu)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.system(size: 12))
        .frame(minHeight: 22)
    }
}
