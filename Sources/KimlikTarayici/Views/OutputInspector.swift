#if os(macOS)
import KimlikCore
import SwiftUI

/// The A4 page as it will be saved or printed and the page settings, on grouped surfaces.
/// The settings scroll; Save and Print stay pinned at the bottom so they are never cut off.
struct OutputInspector: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if !(state.scanMode == .multi && state.batch.session.layout == .separatePages) {
                        PanelSection(title: loc("A4 page")) {
                            PageSetPreview(pages: state.outputPreviewPages)
                                .frame(maxHeight: 300)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    scannerSection
                    pageSection
                }
                .padding(16)
            }
            .scrollIndicators(.automatic)
            // The soft edge under the toolbar made the toolbar items flash when the panel closed.
            .scrollEdgeEffectHidden(true, for: .top)
            if state.showsPageActions {
                actions
            }
        }
        .frame(maxHeight: .infinity)
    }

    @State private var showsAdvanced = false

    private var scannerSection: some View {
        PanelSection(title: loc("Scanner")) {
            Group {
                SettingRow(title: loc("Device")) {
                    Picker("Device", selection: Bindable(state.connection).selectedScannerID) {
                        ForEach(state.connection.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
                        Text("By IP Address…").tag(Optional(ScannerConnection.manualScannerID))
                        Text("Demo Scanner").tag(Optional(ScannerConnection.demoScannerID))
                    }
                    .frame(maxWidth: 150)
                }
                if state.connection.selectedScannerID == ScannerConnection.manualScannerID {
                    ManualAddressField(connection: state.connection)
                }
                // The whole row toggles, not just the chevron; the body slides in like the columns do.
                Button {
                    withAnimation(.smooth(duration: 0.3)) { showsAdvanced.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .rotationEffect(.degrees(showsAdvanced ? 90 : 0))
                        Text(loc("Advanced"))
                        Spacer(minLength: 0)
                    }
                    .contentShape(.rect)
                    .foregroundStyle(Theme.textPrimary)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(showsAdvanced ? .isSelected : [])
                if showsAdvanced {
                    advancedSettings
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }
            }
            .disabled(state.scanner.isScanning)
        }
    }

    private var advancedSettings: some View {
        VStack(alignment: .leading, spacing: 14) {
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
                // Few options: they show inline in the panel instead of a separate popup.
                Picker("Size", selection: Bindable(state.settings).sizeMode) {
                    ForEach(SizeMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.radioGroup)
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

    /// Save is always the primary action; print is the secondary glass beside it. Both share one glass group,
    /// stacked when the panel is narrow.
    private var actions: some View {
        GlassEffectContainer(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { saveButton; printButton }
                VStack(spacing: 8) { saveButton; printButton }
            }
        }
        .controlSize(.large)
        .buttonBorderShape(.capsule)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var saveButton: some View {
        Button {
            Task { await state.savePDF() }
        } label: {
            Label {
                Text("Save A4 PDF…")
            } icon: {
                Image(systemName: "square.and.arrow.down").font(.system(size: 15, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.glassProminent)
        .tint(Theme.primaryGlass)
        // A fixed light label vanished on the pale disabled glass.
        .foregroundStyle(state.canSave ? Theme.onPrimaryGlass : Theme.textSecondary)
        .disabled(!state.canSave)
        .help(state.canSave ? "" : loc("Scan a card first"))
    }

    private var printButton: some View {
        Button {
            Task { await state.printPage() }
        } label: {
            Label {
                Text(loc("Print (\(OutputSettings.fullScale))…"))
            } icon: {
                Image(systemName: "printer").font(.system(size: 15, weight: .medium))
            }
            .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.glass)
        .disabled(!state.canSave)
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
#endif
