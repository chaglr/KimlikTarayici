import AppKit
import Foundation

/// Scanner reachability: the status monitor, cancelling a scan and the watchdog for a silent scanner.
extension AppState {
    /// Scanning makes no sense while the scanner is known to be unreachable.
    var canStartScan: Bool { !isScanning && printer.health != .unreachable }

    func startMonitoring() {
        printer.start(
            resolve: { [weak self] in await self?.lookupForMonitor() ?? .noScanner },
            onTick: { [weak self] in self?.watchConnection() }
        )
    }

    /// Re-resolves the scanner (its IP address may have changed) and checks it again right away.
    func reconnect() {
        forgetScanner()
        startMonitoring()
        Task { await refreshCapabilities() }
    }

    /// A selected scanner whose address cannot be found counts as offline, not as "still searching".
    private func lookupForMonitor() async -> PrinterMonitor.Lookup {
        if let url = try? await baseURL() { return .found(url) }
        let selected = selectedScannerID == Self.manualScannerID
            || discovery.scanners.contains { $0.id == selectedScannerID }
        return selected ? .offline : .noScanner
    }

    func cancelScan() {
        scanTask?.cancel()
    }

    func openPrinterWebPage() {
        guard let url = printer.webPage else { return }
        NSWorkspace.shared.open(url)
    }

    func watchConnection() {
        guard let since = printer.unreachableSince else { return }
        let silence = Date.now.timeIntervalSince(since)
        // A discovered scanner may have come back under a new address; look it up again.
        if silence > 8, selectedScannerID != Self.manualScannerID { resolvedBaseURL = nil }
        if isScanning, silence > Self.stallLimit {
            scanStalled = true
            scanTask?.cancel()
        }
    }
}
