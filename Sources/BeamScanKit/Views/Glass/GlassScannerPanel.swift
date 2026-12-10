import BeamScanCore
import SwiftUI

/// Everything about the scanner in one floating glass column, kept short enough to need no scrolling: a one-line header
/// with the device, its state and three icon actions; the device; the scan settings, with brightness and contrast in a
/// popover; the ink as round gauges; the power folded away. Made of a grouped `Form`, so it looks like System Settings.
struct GlassScannerPanel: View {
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels
    @Environment(\.openURL) private var openURL
    @State private var confirmsForgetting = false
    @State private var showsAdjustments = false
    @State private var showsCalibration = false

    static let width: CGFloat = 320

    var body: some View {
        @Bindable var connection = state.connection
        @Bindable var settings = state.settings
        Form {
            Section { deviceRows(connection) }
            Section { scanRows(settings, connection) }
                .disabled(state.scanner.isScanning)
            if let info = connection.printer.deviceInfo { GlassPrinterDetails(info: info, webPage: connection.printer.webPage) }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        // The one-line header is the column's pinned name (rule 18); a separate title line would make it scroll (rule 12).
        // A plain inset, not a bar: the bar drew a lighter band under the header (rule 12: no seam). The column does not
        // scroll, so it needs no scroll edge.
        .safeAreaInset(edge: .top, spacing: 0) {
            header
                .padding(.leading, GlassMetrics.formInset)
                #if os(macOS)
                .padding(.trailing, GlassMetrics.formInset)
                #endif
                .padding(.top, GlassMetrics.unit * 2)
        }
        .closesOnEscape { panels.showsScanner = false }
        .takesKeysOnAppear()
        .sheet(isPresented: $showsCalibration) { CalibrationSheet(state: state) }
        .confirmationDialog("Forget Saved Certificate", isPresented: $confirmsForgetting) {
            Button("Forget Saved Certificate", role: .destructive) {
                ScannerTLS.forgetPin(scannerID: state.connection.trustID)
                Task { await state.connection.reconnect() }
            }
        }
    }

    // MARK: - Header

    /// The device and how it is doing on the left, what can be done about it on the right: one line.
    private var header: some View {
        let connection = state.connection
        return VStack(alignment: .leading, spacing: GlassMetrics.unit) {
            HStack(spacing: GlassMetrics.unit * 1.5) {
                // Drawn to its outline, without a font's side bearing, so it starts on the sections' edge.
                Image(systemName: "scanner").resizable().scaledToFit().symbolRenderingMode(.hierarchical)
                    .frame(width: GlassMetrics.headerSymbolWidth, height: GlassMetrics.symbolHeight)
                VStack(alignment: .leading, spacing: 2) {
                    // The device's name is the Device row's value; the header names the column, as Apple Intelligence's does.
                    Text("Scanner").font(.headline).lineLimit(1).accessibilityAddTraits(.isHeader)
                    Label {
                        Text(connection.printer.health.title)
                    } icon: {
                        Image(systemName: "circle.fill").imageScale(.small).foregroundStyle(connection.printer.health.color)
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                actions
            }
            .help(connection.printer.health.detail)
            // The network search does not concern the Demo Scanner.
            if let problem = connection.discovery.problem, !connection.isDemo {
                Label(problem, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange)
            }
        }
    }

    /// Open the printer's page, reconnect, forget the saved certificate: three symbols in one group.
    private var actions: some View {
        ControlGroup {
            Button { state.connection.printer.webPage.map { openURL($0) } } label: {
                Label("Open Web Page", systemImage: "safari")
            }
            .disabled(state.connection.printer.webPage == nil)
            .help("Open Web Page")
            Button { Task { await state.reconnect() } } label: {
                Label("Reconnect", systemImage: "arrow.clockwise")
            }
            .help("Reconnect")
            Button(role: .destructive) { confirmsForgetting = true } label: {
                Label("Forget Saved Certificate", systemImage: "key.slash")
            }
            .disabled(state.connection.selectedScannerID == nil)
            .help("Forget Saved Certificate")
        }
        .labelStyle(.iconOnly)
        .fixedSize()
    }

    // MARK: - Sections

    @ViewBuilder
    private func deviceRows(_ connection: ScannerConnection) -> some View {
        @Bindable var connection = connection
        Picker("Device", selection: $connection.selectedScannerID) {
            ForEach(connection.discovery.scanners) { Text($0.name).tag(Optional($0.id)) }
            if let offline = connection.offlineScannerID {
                Text("Saved Scanner (Offline)").tag(Optional(offline))
            }
            Text("By IP Address…").tag(Optional(ScannerConnection.manualScannerID))
            Text("Demo Scanner").tag(Optional(ScannerConnection.demoScannerID))
        }
        if connection.offersDemoScanner {
            Button("Try the Demo Scanner") { connection.selectedScannerID = ScannerConnection.demoScannerID }
        }
        if connection.isManual {
            LabeledContent("IP address") { ManualAddressField(connection: connection) }
        }
        ViewThatFits(in: .horizontal) {
            HStack(spacing: GlassMetrics.unit) {
                address(connection).fixedSize()
                Spacer(minLength: 0)
                calibrationButton(connection)
            }
            VStack(alignment: .leading, spacing: GlassMetrics.unit) {
                address(connection)
                calibrationButton(connection)
            }
        }
    }

    private func address(_ connection: ScannerConnection) -> some View {
        HStack(spacing: 4) {
            Text(verbatim: connection.printer.host ?? "–").textSelection(.enabled).truncationMode(.middle)
            Text(verbatim: "·")
            if let checked = connection.printer.lastChecked {
                Text(checked, format: .relative(presentation: .named))
            } else {
                Text("–")
            }
        }
        .font(.footnote)
        // `.secondary`, not `.tertiary`: tertiary footnote text measured 2.2:1 on the dark column glass.
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }

    @ViewBuilder
    private func calibrationButton(_ connection: ScannerConnection) -> some View {
        if connection.suggestsCalibration {
            Button("Calibrate…") { showsCalibration = true }
                .controlSize(.small)
                .fixedSize()
                .disabled(state.scanner.isScanning)
        }
    }

    @ViewBuilder
    private func scanRows(_ settings: OutputSettings, _ connection: ScannerConnection) -> some View {
        @Bindable var settings = settings
        Picker("Color", selection: $settings.color) { ForEach(ScanColor.allCases) { Text($0.title).tag($0) } }
            .pickerStyle(.segmented)
        Picker("Resolution", selection: $settings.dpi) {
            ForEach(connection.resolutions, id: \.self) { Text(verbatim: "\($0) dpi").tag($0) }
        }
        Picker("Scan Mode", selection: $settings.scanIntent) { ForEach(ScanIntent.allCases) { Text($0.title).tag($0) } }
        if let summary = adjustmentSummary(settings, connection) {
            Button { showsAdjustments = true } label: {
                HStack {
                    Text(verbatim: "\(loc("Brightness")) · \(loc("Contrast"))")
                    Spacer()
                    Text(verbatim: summary).foregroundStyle(.secondary)
                    Image(systemName: "chevron.right").font(.footnote).foregroundStyle(.tertiary)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $showsAdjustments, arrowEdge: .leading) {
                Form { ScannerAdjustmentControls() }
                    .formStyle(.grouped)
                    .frame(width: 300)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// "Automatic" while both are left to the scanner, else how far each is from its normal, as a percentage of its
    /// range; nil when the scanner offers neither.
    private func adjustmentSummary(_ settings: OutputSettings, _ connection: ScannerConnection) -> String? {
        guard let caps = connection.scannerCapabilities,
              caps.brightnessSupport != nil || caps.contrastSupport != nil else { return nil }
        guard settings.brightness != nil || settings.contrast != nil else { return loc("Automatic") }
        func percent(_ value: Int?, _ support: ScanAdjustmentSupport?) -> String? {
            guard let support, support.max > support.min else { return nil }
            let span = Double(support.max - support.min)
            return ((Double((value ?? support.normal) - support.normal) / span) * 100).formatted(.number.precision(.fractionLength(0)))
        }
        return [percent(settings.brightness, caps.brightnessSupport), percent(settings.contrast, caps.contrastSupport)]
            .compactMap(\.self).joined(separator: " · ")
    }
}

/// What the printer itself reports (HP LEDM or IPP): the ink as round gauges in one row, the power and firmware
/// folded away, and anything needing attention.
private struct GlassPrinterDetails: View {
    let info: BeamScanCore.PrinterDetails
    let webPage: URL?
    @Environment(\.openURL) private var openURL

    private var attention: [String] {
        let items = info.attention.map { item in
            switch item {
            case .inkLow: loc("Ink is low")
            case .inkVeryLow: loc("Ink is very low")
            case .inkEmpty: loc("Ink or toner is empty")
            case .cartridgeMissing: loc("Cartridge missing")
            case .documentFeederJam: loc("Document feeder jam")
            case .documentFeederDoorOpen: loc("Document feeder door open")
            case .paperTrayEmptyOrOpen: loc("Paper tray empty or open")
            case .paperJam: loc("Paper jam")
            case .doorOrCoverOpen: loc("Close the door or cover")
            }
        }
        return info.state == .stopped ? [loc("Printer stopped")] + items : items
    }

    /// Marker name, or a name for its color; HP reports label codes such as "K" and "CMY".
    private func label(_ ink: BeamScanCore.PrinterDetails.InkLevel) -> String {
        switch ink.name {
        case "CMY": return loc("Color")
        case "K": return loc("Black")
        case "": break
        default: return ink.name
        }
        if ink.colors.count > 1 { return loc("Color") }
        if let color = ink.colors.first, color.red + color.green + color.blue < 0.3 { return loc("Black") }
        return loc("Ink")
    }

    /// The ink's own colour for its gauge, orange when it is nearly out.
    private func tint(_ ink: BeamScanCore.PrinterDetails.InkLevel) -> Color {
        if let percent = ink.percent, percent <= 15 { return .orange }
        guard let color = ink.colors.first else { return .accentColor }
        return Color(red: color.red, green: color.green, blue: color.blue)
    }

    var body: some View {
        if !info.inkLevels.isEmpty {
            Section {
                HStack(alignment: .top, spacing: GlassMetrics.margin) {
                    ForEach(Array(info.inkLevels.enumerated()), id: \.offset) { _, ink in
                        VStack(spacing: GlassMetrics.unit / 2) {
                            Gauge(value: Double(ink.percent ?? 0), in: 0...100) {
                                Text(verbatim: label(ink))
                            } currentValueLabel: {
                                if let percent = ink.percent { Text(percent, format: .percent.scale(1)) } else { Text("–") }
                            }
                            .gaugeStyle(.accessoryCircularCapacity)
                            .tint(tint(ink))
                            Text(verbatim: label(ink)).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        if let power = info.power {
            Section {
                DisclosureGroup("Power") {
                    if let minutes = power.sleepAfterMinutes { Text(loc("Sleeps after \(duration(minutes))")) }
                    if power.autoOffEnabled == true {
                        if let minutes = power.autoOffAfterMinutes {
                            Text(loc("Turns itself off after \(duration(minutes)) idle"))
                        }
                        Text("To keep the scanner reachable, set Auto-Off to Never in the printer's settings.")
                            .foregroundStyle(.secondary)
                    } else if power.autoOffEnabled == false {
                        Text("Auto-Off is disabled")
                    }
                }
            }
        }
        if let firmware = info.firmware { firmwareSection(firmware) }
        if !attention.isEmpty {
            Section {
                ForEach(attention, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
            }
        }
    }

    /// The printer updates itself from HP; the app shows the version and says when an update is waiting.
    private func firmwareSection(_ firmware: HPPrinterStatus.Firmware) -> some View {
        Section {
            DisclosureGroup("Firmware") {
                HStack {
                    Text(verbatim: firmware.version).textSelection(.enabled)
                    if let date = firmware.date { Text(date, format: .dateTime.day().month().year()) }
                }
                if firmware.installsUpdates == true {
                    Text("Installs updates itself")
                } else if firmware.installsUpdates == false {
                    Text("Automatic updates are off")
                }
            }
            if firmware.updateAvailable {
                Label("Printer update available", systemImage: "arrow.down.circle").foregroundStyle(.orange)
                if let webPage { Button("Open Web Page") { openURL(webPage) } }
            }
        }
    }

    private func duration(_ minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = minutes.isMultiple(of: 60) ? [.hour] : [.hour, .minute]
        return formatter.string(from: TimeInterval(minutes) * 60) ?? minutes.formatted()
    }
}
