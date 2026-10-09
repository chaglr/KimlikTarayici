import KimlikCore
import SwiftUI

extension PrinterMonitor.Health {
    var color: Color {
        switch self {
        case .searching: .gray
        case .ready: .green
        case .busy: .yellow
        case .unreachable: .red
        case .problem: .orange
        }
    }
}

/// "● HP OfficeJet · Ready" on a glass capsule; click for details and actions.
struct ScannerStatusControl: View {
    let connection: ScannerConnection
    @State private var showsDetails = false

    var body: some View {
        Button {
            showsDetails.toggle()
        } label: {
            HStack(spacing: 7) {
                StatusDot(health: connection.printer.health)
                Text(verbatim: "\(connection.scannerName) · \(connection.printer.health.title)")
                    .font(.callout.weight(.medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: 260)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .themeGlass(in: .capsule)
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(loc("Scanner network status: \(connection.printer.health.title)"))
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            PrinterDetails(connection: connection) { showsDetails = false }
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
private struct PrinterDetails: View {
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
