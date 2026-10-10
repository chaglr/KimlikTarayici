import KimlikCore
import SwiftUI

/// The A4 page as it will be saved or printed and the page settings, on grouped surfaces.
/// The settings scroll; Save and Print stay pinned at the bottom so they are never cut off.
struct OutputInspector: View {
    @Environment(AppState.self) private var state
    /// Hides the panel; the button lives in the panel's own header.
    var onHide: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                ColumnToggle(symbol: "sidebar.right", help: loc("Show/hide the A4 preview panel (⌥⌘I)"), action: onHide)
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if !(state.scanMode == .multi && state.batch.session.layout == .separatePages) {
                        PanelSection(title: loc("A4 page")) {
                            PageSetPreview(pages: state.outputPreviewPages)
                                .frame(maxHeight: 170)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                    }
                    scannerSection
                    pageSection
                }
                .padding(16)
            }
            .scrollIndicators(.automatic)
            if state.showsPageActions {
                Divider()
                actions
            }
        }
        .frame(width: 280)
        .frame(maxHeight: .infinity)
        .overlay(alignment: .leading) {
            Rectangle().fill(Theme.separator).frame(width: 1)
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
                DisclosureGroup(loc("Advanced")) {
                    SettingRow(title: loc("Resolution")) {
                        Picker("Resolution", selection: Bindable(state.settings).dpi) {
                            ForEach(state.connection.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
                        }
                    }
                    Picker("Color", selection: Bindable(state.settings).color) {
                        ForEach(ScanColor.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    SettingRow(title: loc("File")) {
                        Picker("File", selection: Bindable(state.settings).fileSizeLimit) {
                            ForEach(FileSizeLimit.allCases) { Text($0.title).tag($0) }
                        }
                    }
                }
            }
            .disabled(state.scanner.isScanning)
        }
    }

    private var pageSection: some View {
        let options = OutputSettings.PageOptions(
            mode: state.scanMode, sideCount: state.outputCards.reduce(0) { $0 + $1.pageSides.count },
            cardCount: state.outputCards.count,
            cardLimit: OutputSettings.realSizeCardLimit
        )
        return PanelSection(title: loc("Page")) {
            if options.showsLayout {
                SettingRow(title: loc("Layout")) {
                    Picker("Layout", selection: Bindable(state.settings).arrangement) {
                        ForEach(Arrangement.allCases) { Text($0.title).tag($0) }
                    }
                }
                .transition(.opacity)
            }
            SettingRow(title: loc("Size")) {
                Picker("Size", selection: Bindable(state.settings).sizeMode) {
                    ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
                }
            }
            if options.showsOverflow {
                SettingRow(title: loc("Extra cards")) {
                    Picker("Extra cards", selection: Bindable(state.settings).overflow) {
                        ForEach(Overflow.allCases) { Text($0.title).tag($0) }
                    }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: options)
    }

    /// A complete single-card page is the point of the app: saving is its primary action then.
    private var savesFirst: Bool {
        state.scanMode == .single && state.deck.nextStep == nil
    }

    private var saveButton: some View {
        Button {
            Task { await state.savePDF() }
        } label: {
            Label("Save A4 PDF…", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity)
        }
        .disabled(!state.canSave)
    }

    private var actions: some View {
        VStack(spacing: 8) {
            if savesFirst {
                saveButton.buttonStyle(.glassProminent).tint(Theme.primaryGlass)
            } else {
                saveButton.buttonStyle(.glass).tint(nil)
            }
            Button {
                Task { await state.printPage() }
            } label: {
                Label(loc("Print (\(OutputSettings.fullScale))…"), systemImage: "printer").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(!state.canSave)
        }
        .controlSize(.large)
        .padding(16)
    }
}

/// Section header above a raised surface holding the section's rows.
private struct PanelSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).sectionHeader()
            VStack(alignment: .leading, spacing: 10) {
                content
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .themeSurface(cornerRadius: 12)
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
        .font(.callout)
        .frame(minHeight: 22)
    }
}
