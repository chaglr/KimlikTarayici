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

/// "● HP OfficeJet · Hazır" in an outline capsule; click for details and actions.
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
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: 260)
            .themeOutlineCapsule()
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(loc("Tarayıcının ağ durumu: \(connection.printer.health.title)"))
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            PrinterDetails(connection: connection) { showsDetails = false }
                .padding(18)
                .frame(width: 340)
                .presentationBackground(Theme.background)
        }
    }
}

struct StatusDot: View {
    let health: PrinterMonitor.Health

    var body: some View {
        Circle()
            .fill(health.color.gradient)
            .frame(width: 8, height: 8)
            .shadow(color: health.color.opacity(0.8), radius: 4)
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
            ?? (connection.isManual ? loc("Elle girilen adres") : loc("Tarayıcı"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tarayıcı").themeLabel()
            HStack(spacing: 8) {
                StatusDot(health: connection.printer.health)
                Text(connection.printer.health.title).font(.system(size: 22, weight: .light))
            }
            Text(connection.printer.health.detail).font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let problem = connection.discovery.problem {
                WarningBanner(text: problem)
            }
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                GridRow {
                    Text("Cihaz").foregroundStyle(Theme.textSecondary)
                    Text(name).lineLimit(1)
                }
                GridRow {
                    Text("Adres").foregroundStyle(Theme.textSecondary)
                    Text(connection.printer.host ?? "–").textSelection(.enabled)
                }
                GridRow {
                    Text("Son kontrol").foregroundStyle(Theme.textSecondary)
                    if let checked = connection.printer.lastChecked {
                        Text(checked, format: .relative(presentation: .named))
                    } else {
                        Text("–")
                    }
                }
            }
            .font(.callout)
            HStack(spacing: 8) {
                Button("Web sayfasını aç", systemImage: "safari") { connection.printer.webPage.map { openURL($0) } }
                    .disabled(connection.printer.webPage == nil)
                Button("Yeniden bağlan", systemImage: "arrow.clockwise") { Task { await state.reconnect() } }
            }
            .buttonStyle(.pill)
            Button("Cihazı değiştir…", systemImage: "gearshape") {
                close()
                openSettings()
            }
            .buttonStyle(.pill)
            .disabled(state.scanner.isScanning)
        }
        .foregroundStyle(Theme.textPrimary)
    }
}
