import BeamScanCore
import SwiftUI

extension PrinterMonitor.Health {
    var color: Color {
        switch self {
        case .searching: .gray
        case .ready: .green
        case .busy: .yellow
        case .unreachable: .red
        case .problem: .orange
        case .untrusted, .identityChanged: .red
        }
    }
}

#if os(macOS)
/// Short device name and a status dot on a glass capsule; click for details and actions.
struct ScannerStatusControl: View {
    /// Narrowest the capsule gets: the status dot and the start of the name.
    private static let minimumWidth: CGFloat = 60
    let connection: ScannerConnection
    @State private var showsDetails = false

    var body: some View {
        Button {
            showsDetails.toggle()
        } label: {
            HStack(spacing: 7) {
                StatusDot(health: connection.printer.health)
                Text(verbatim: connection.scannerName.replacingOccurrences(of: " series", with: ""))
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .frame(minWidth: Self.minimumWidth, maxWidth: 260, alignment: .leading)
        }
        // The toolbar draws the glass; only the height is fixed so a narrow window shortens the name.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityLabel(Text(verbatim: connection.scannerName))
        .accessibilityValue(Text(verbatim: connection.printer.health.title))
        .help(loc("Scanner network status: \(connection.printer.health.title)"))
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            PrinterDetailsPopover(connection: connection) { showsDetails = false }
                .padding(18)
                .frame(width: 340)
        }
    }
}

struct StatusDot: View {
    let health: PrinterMonitor.Health

    var body: some View {
        Circle()
            .fill(health.color.gradient)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

/// Name, address, state and last check, plus "open web page", "reconnect" and "change device".
private struct PrinterDetailsPopover: View {
    let connection: ScannerConnection
    let close: () -> Void
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL
    @Environment(\.openSettings) private var openSettings

    private var name: String {
        connection.discovery.scanner(matching: connection.selectedScannerID)?.name
            ?? (connection.isManual ? loc("Manually entered address") : loc("Scanner"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Scanner").sectionHeader()
            HStack(spacing: 8) {
                StatusDot(health: connection.printer.health)
                Text(connection.printer.health.title).font(.title3.weight(.semibold))
                if connection.printer.health == .ready, connection.printer.deviceInfo?.isInPowerSave == true {
                    Text("Asleep: wakes up when you scan")
                        .font(.callout).foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Text(connection.printer.health.detail).font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let problem = connection.discovery.problem {
                WarningBanner(text: problem)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                GridRow {
                    Text("Device").foregroundStyle(Theme.textSecondary)
                    Text(name).lineLimit(1)
                }
                GridRow {
                    Text("Address").foregroundStyle(Theme.textSecondary)
                    Text(connection.printer.host ?? "–").textSelection(.enabled)
                }
                GridRow {
                    Text("Last checked").foregroundStyle(Theme.textSecondary)
                    if let checked = connection.printer.lastChecked {
                        Text(checked, format: .relative(presentation: .named))
                    } else {
                        Text("–")
                    }
                }
            }
            .font(.callout)
            if let info = connection.printer.deviceInfo {
                Divider()
                DeviceDetailsSection(info: info)
            }
            Divider()
            HStack(spacing: 8) {
                Button("Open Web Page", systemImage: "safari") { connection.printer.webPage.map { openURL($0) } }
                    .disabled(connection.printer.webPage == nil)
                Button("Reconnect", systemImage: "arrow.clockwise") { Task { await state.reconnect() } }
            }
            Button("Change Device…", systemImage: "gearshape") {
                close()
                openSettings()
            }
            .disabled(state.scanner.isScanning)
        }
        .foregroundStyle(Theme.textPrimary)
    }
}

/// Optional management details (HP LEDM or IPP); the existing web-page button opens the printer's settings.
struct DeviceDetailsSection: View {
    let info: BeamScanCore.PrinterDetails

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
        let colors = ink.colors
        if colors.count > 1 { return loc("Color") }
        if let color = colors.first, color.red + color.green + color.blue < 0.3 { return loc("Black") }
        return loc("Ink")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !info.inkLevels.isEmpty {
                Text("Ink").sectionHeader()
                ForEach(Array(info.inkLevels.enumerated()), id: \.offset) { _, ink in
                    let label = label(ink)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            ForEach(Array(ink.colors.prefix(3).enumerated()), id: \.offset) { _, color in
                                Circle()
                                    .fill(Color(red: color.red, green: color.green, blue: color.blue))
                                    .stroke(Theme.textSecondary.opacity(0.5), lineWidth: 0.5)
                                    .frame(width: 8, height: 8)
                                    .accessibilityHidden(true)
                            }
                            Text(verbatim: label)
                            Spacer()
                            if let percent = ink.percent {
                                Text(percent, format: .percent.scale(1))
                            } else {
                                Text("–")
                            }
                        }
                        if let percent = ink.percent {
                            ProgressView(value: Double(percent), total: 100)
                                .tint(percent <= 15 ? Theme.warning : Theme.accent)
                                .controlSize(.small)
                                .accessibilityLabel(Text(verbatim: label))
                                .accessibilityValue(Text(percent, format: .percent.scale(1)))
                        }
                    }
                    .font(.callout)
                }
            }
            if let power = info.power {
                Text("Power").sectionHeader()
                if let minutes = power.sleepAfterMinutes {
                    Text(loc("Sleeps after \(duration(minutes))"))
                }
                if power.autoOffEnabled == true {
                    if let minutes = power.autoOffAfterMinutes {
                        Text(loc("Turns itself off after \(duration(minutes)) idle"))
                    }
                    Text("To keep the scanner reachable, set Auto-Off to Never in the printer's settings.")
                        .foregroundStyle(Theme.textSecondary)
                } else if power.autoOffEnabled == false {
                    Text("Auto-Off is disabled")
                }
            }
            if !attention.isEmpty {
                Text("Attention").sectionHeader()
                ForEach(attention, id: \.self) { text in
                    Label(text, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Theme.warning)
                }
            }
        }
        .font(.callout)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func duration(_ minutes: Int) -> String {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = minutes.isMultiple(of: 60) ? [.hour] : [.hour, .minute]
        return formatter.string(from: TimeInterval(minutes) * 60) ?? minutes.formatted()
    }
}
#endif
