import KimlikCore
import SwiftUI

/// The Settings window (⌘,): scanner, output and templates.
struct SettingsView: View {
    var body: some View {
        TabView {
            Tab(loc("Tarayıcı"), systemImage: "scanner") { ScannerSettingsTab() }
            Tab(loc("Çıktı"), systemImage: "doc.text") { OutputSettingsTab() }
            Tab(loc("Kalıplar"), systemImage: "line.3.horizontal") {
                ScrollView { TemplateManagerContent().padding(20) }
            }
        }
        .frame(width: 520, height: 440)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }
}

private struct ScannerSettingsTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var connection = state.connection
        @Bindable var settings = state.settings
        Form {
            Picker("Cihaz", selection: $connection.selectedScannerID) {
                ForEach(connection.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                Text("IP adresi ile…").tag(Optional(ScannerConnection.manualScannerID))
            }
            if connection.isManual {
                LabeledContent("IP adresi") { ManualAddressField(connection: connection) }
                Text("Port yazılmazsa 8080 kullanılır.").font(.caption).foregroundStyle(.secondary)
            }
            Picker("Çözünürlük", selection: $settings.dpi) {
                ForEach(connection.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
            }
            Picker("Renk", selection: $settings.color) {
                ForEach(ScanColor.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
        }
        .formStyle(.grouped)
        .disabled(state.scanner.isScanning)
    }
}

private struct OutputSettingsTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var settings = state.settings
        Form {
            Picker("Yerleşim", selection: $settings.arrangement) {
                ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
            }
            Picker("Boyut", selection: $settings.sizeMode) {
                ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
            }
            Picker("Dosya", selection: $settings.fileSizeLimit) {
                ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
            }
            Picker("Fazlası için", selection: $settings.overflow) {
                ForEach(Overflow.allCases) { Text($0.title).tag($0) }
            }
        }
        .formStyle(.grouped)
    }
}
