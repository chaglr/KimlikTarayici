import KimlikCore
import SwiftUI

/// The A4 page as it will be saved or printed and the page settings, on dark Mint panels.
/// The settings scroll; Save and Print stay pinned at the bottom so they are never cut off.
struct OutputInspector: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    PanelSection(title: loc("A4 page")) {
                        PageSetPreview(pages: state.export.previewPages)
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
        PanelSection(title: loc("Scanner")) {
            Group {
                SettingRow(title: loc("Device")) {
                    Picker("Device", selection: Bindable(state.connection).selectedScannerID) {
                        ForEach(state.connection.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                        Text("By IP Address…").tag(Optional(ScannerConnection.manualScannerID))
                    }
                    .frame(maxWidth: 150)
                }
                if state.connection.selectedScannerID == ScannerConnection.manualScannerID {
                    ManualAddressField(connection: state.connection)
                }
                SettingRow(title: loc("Resolution")) {
                    Picker("Resolution", selection: Bindable(state.settings).dpi) {
                        ForEach(state.connection.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
                    }
                }
                ThemeSegmented(selection: Bindable(state.settings).color, options: ScanColor.allCases) { $0.title }
            }
            .disabled(state.scanner.isScanning)
        }
    }

    private var pageSection: some View {
        PanelSection(title: loc("Page")) {
            SettingRow(title: loc("Layout")) {
                Picker("Layout", selection: Bindable(state.settings).arrangement) {
                    ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
                }
            }
            SettingRow(title: loc("Size")) {
                Picker("Size", selection: Bindable(state.settings).sizeMode) {
                    ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
                }
            }
            SettingRow(title: loc("Extra cards")) {
                Picker("Extra cards", selection: Bindable(state.settings).overflow) {
                    ForEach(Overflow.allCases) { Text($0.title).tag($0) }
                }
            }
            SettingRow(title: loc("File")) {
                Picker("File", selection: Bindable(state.settings).fileSizeLimit) {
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
                Label("Save A4 PDF…", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill)
            .disabled(!state.canSave)
            Button {
                Task { await state.printPage() }
            } label: {
                Label(loc("Print (\(OutputSettings.fullScale))…"), systemImage: "printer").frame(maxWidth: .infinity)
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
