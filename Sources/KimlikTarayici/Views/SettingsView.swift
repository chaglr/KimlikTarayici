#if os(macOS)
import KimlikCore
import SwiftUI

/// The Settings window (⌘,): scanner, output and templates.
struct SettingsView: View {
    @State private var selectedTab = "general"
    private let navigation = IntelligenceSettingsNavigation.shared
    @State private var language = LanguagePreference()

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab(loc("General"), systemImage: "gearshape", value: "general") { GeneralSettingsTab(language: language) }
            Tab(loc("Scanner"), systemImage: "scanner", value: "scanner") { ScannerSettingsTab() }
            Tab(loc("Intelligence"), systemImage: "sparkles", value: "intelligence") { IntelligenceSettingsTab() }
            Tab(loc("Output"), systemImage: "doc.text", value: "output") { OutputSettingsTab() }
            Tab(loc("Templates"), systemImage: "person.text.rectangle", value: "templates") {
                ScrollView { TemplateManagerContent().padding(20) }
            }
        }
        .frame(minWidth: 520, minHeight: 440)
        .tint(Theme.accent)
        .onAppear { selectRequestedTab() }
        .onChange(of: navigation.selectIntelligence) { _, _ in selectRequestedTab() }
    }
    private func selectRequestedTab() {
        if navigation.selectIntelligence {
            selectedTab = "intelligence"
            navigation.selectIntelligence = false
        }
    }

}

private struct GeneralSettingsTab: View {
    @Bindable var language: LanguagePreference
    @Environment(AppState.self) private var state
    @AppStorage(InterfaceStyle.defaultsKey) private var interfaceStyle = InterfaceStyle.default

    var body: some View {
        Form {
            Section {
                Picker("Interface", selection: $interfaceStyle) {
                    Text("Glass").tag(InterfaceStyle.glass)
                    Text("Classic").tag(InterfaceStyle.classic)
                }
            }
            Section {
                Picker("Language", selection: $language.selection) {
                    ForEach(AppLanguage.allCases) { option in
                        if let name = option.nativeName {
                            Text(verbatim: name).tag(option)
                        } else {
                            Text("System").tag(option)
                        }
                    }
                }
                if language.needsRestart {
                    LabeledContent {
                        Button("Restart Now") { Task { await language.relaunch() } }
                    } label: {
                        Text("Restart Beam Scan to apply the language.")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    .transition(.opacity)
                }
            }
            Section { DocumentCountryPicker(templates: state.templates) }
        }
        .formStyle(.grouped)
        .animation(.easeInOut(duration: 0.2), value: language.needsRestart)
    }
}

private struct ScannerSettingsTab: View {
    @Environment(AppState.self) private var state
    @State private var showsCalibration = false

    var body: some View {
        @Bindable var connection = state.connection
        @Bindable var settings = state.settings
        Form {
            Picker("Device", selection: $connection.selectedScannerID) {
                ForEach(connection.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                if let offline = connection.offlineScannerID {
                    Text("Saved Scanner (Offline)").tag(Optional(offline))
                }
                Text("By IP Address…").tag(Optional(ScannerConnection.manualScannerID))
                Text("Demo Scanner").tag(Optional(ScannerConnection.demoScannerID))
            }
            if connection.isManual {
                LabeledContent("IP address") { ManualAddressField(connection: connection) }
                Text("Without a port, the usual ports are tried.").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            // Only for a scanner whose certificate changed on purpose (firmware update, factory reset).
            Button("Forget Saved Certificate") {
                ScannerTLS.forgetPin(scannerID: connection.trustID)
                Task { await connection.reconnect() }
            }
            .disabled(connection.selectedScannerID == nil)
            Picker("Resolution", selection: $settings.dpi) {
                ForEach(connection.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
            }
            Picker("Color", selection: $settings.color) {
                ForEach(ScanColor.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            Picker("Scan Mode", selection: $settings.scanIntent) {
                ForEach(ScanIntent.allCases) { Text($0.title).tag($0) }
            }
            ScannerAdjustmentControls()
            Text("Photo keeps the card's portrait and colors closest to the original. Not every scanner offers every mode.")
                .font(.caption).foregroundStyle(Theme.textSecondary)
            ScannerCalibrationRow(showsWizard: $showsCalibration)
        }
        .formStyle(.grouped)
        .disabled(state.scanner.isScanning)
        .sheet(isPresented: $showsCalibration) { CalibrationSheet(state: state) }
    }
}

private struct OutputSettingsTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var settings = state.settings
        Form {
            Picker("Layout", selection: $settings.arrangement) {
                ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
            }
            Toggle("Searchable PDF for documents (OCR)", isOn: $settings.searchablePDF)
            Picker("File", selection: $settings.fileSizeLimit) {
                ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
            }
        }
        .formStyle(.grouped)
    }
}
#else
import KimlikCore
import SwiftUI

/// Settings on iPhone, a sheet from the toolbar's menu. iOS keeps an app's language on its own page in Settings.
struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var state
    @State private var showsCalibration = false

    var body: some View {
        NavigationStack {
            Form {
                Section("General") {
                    LabeledContent("Language") {
                        Button(PlatformText.openSettings) { Platform.openAppSettings() }
                    }
                }
                Section { DocumentCountryPicker(templates: state.templates) }
                Section {
                    NavigationLink("Apple Intelligence") {
                        IntelligenceSettingsTab().navigationTitle("Apple Intelligence")
                    }
                }
                Section("Scanner") { ScannerCalibrationRow(showsWizard: $showsCalibration) }
                    .disabled(state.scanner.isScanning)
            }
            .sheet(isPresented: $showsCalibration) { CalibrationSheet(state: state) }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}
#endif

/// Which country's built-in document templates the app offers, named in the viewer's language.
struct DocumentCountryPicker: View {
    @Bindable var templates: TemplateStore

    var body: some View {
        Picker("Document Country", selection: $templates.country) {
            ForEach(DocumentTemplate.supportedRegions, id: \.self) { code in
                Text(verbatim: Locale.current.localizedString(forRegionCode: code) ?? code).tag(code)
            }
            Text("Other").tag("")
        }
    }
}
