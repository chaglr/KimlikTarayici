import KimlikCore
import SwiftUI

/// Small outline capsule with the coloured dot and the scanner's network state; click for details and actions.
struct PrinterStatusButton: View {
    @Environment(AppState.self) private var state
    @State private var showsDetails = false

    var body: some View {
        Button {
            showsDetails.toggle()
        } label: {
            HStack(spacing: 7) {
                StatusDot(health: state.connection.printer.health)
                Text(state.connection.printer.health.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
            }
            .themeOutlineCapsule()
        }
        .buttonStyle(.plain)
        .fixedSize()
        .help(loc("Tarayıcının ağ durumu: \(state.connection.printer.health.title)"))
        .popover(isPresented: $showsDetails, arrowEdge: .bottom) {
            PrinterDetails()
                .padding(18)
                .frame(width: 340)
                .presentationBackground(Theme.background)
        }
    }
}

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

struct StatusDot: View {
    let health: PrinterMonitor.Health

    var body: some View {
        Circle()
            .fill(health.color.gradient)
            .frame(width: 8, height: 8)
            .shadow(color: health.color.opacity(0.8), radius: 4)
    }
}

/// Name, address, state and last check, plus "open web page" and "reconnect".
struct PrinterDetails: View {
    @Environment(AppState.self) private var state
    @Environment(\.openURL) private var openURL

    private var name: String {
        state.connection.discovery.scanners.first { $0.id == state.connection.selectedScannerID }?.name
            ?? (state.connection.selectedScannerID == ScannerConnection.manualScannerID ? loc("Elle girilen adres") : loc("Tarayıcı"))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Tarayıcı").themeLabel()
            HStack(spacing: 8) {
                StatusDot(health: state.connection.printer.health)
                Text(state.connection.printer.health.title).font(.system(size: 22, weight: .light))
            }
            Text(state.connection.printer.health.detail).font(.callout).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                GridRow {
                    Text("Cihaz").foregroundStyle(Theme.textSecondary)
                    Text(name).lineLimit(1)
                }
                GridRow {
                    Text("Adres").foregroundStyle(Theme.textSecondary)
                    Text(state.connection.printer.host ?? "–").textSelection(.enabled)
                }
                GridRow {
                    Text("Son kontrol").foregroundStyle(Theme.textSecondary)
                    if let checked = state.connection.printer.lastChecked {
                        Text("\(checked, style: .relative) önce")
                    } else {
                        Text("–")
                    }
                }
            }
            .font(.callout)
            HStack(spacing: 8) {
                Button("Web sayfasını aç", systemImage: "safari") { state.connection.printer.webPage.map { openURL($0) } }
                    .disabled(state.connection.printer.webPage == nil)
                Button("Yeniden bağlan", systemImage: "arrow.clockwise") { Task { await state.reconnect() } }
            }
            .buttonStyle(.pill)
        }
        .foregroundStyle(Theme.textPrimary)
    }
}
