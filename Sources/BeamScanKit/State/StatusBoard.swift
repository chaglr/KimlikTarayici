import Foundation
import BeamScanCore

/// The one status line, the warning banner and the error alert, shared by every model.
@MainActor
@Observable
final class StatusBoard {
    /// What Single mode says before the first scan; shown again when the user comes back from another mode.
    static var singleHint: String { loc("Place the card on the glass 3–5 mm away from the edges and click “Scan Next”.") }
    var status = StatusBoard.singleHint {
        // The next step's status ends the notice of the last result.
        didSet { if status != notice { notice = nil } }
    }
    /// The result of a save, a print or a cancel, shown for a few seconds by the glass interface.
    var notice: String?

    /// Sets the status to a result worth a short notice of its own.
    func report(_ message: String) {
        notice = message
        status = message
    }

    /// Shown in its own banner until the next scan, so later status messages cannot hide it.
    var warning: String? {
        didSet { if warning == nil { expiredDocuments.removeAll() } }
    }
    /// Expiry dates stay in memory and are hidden immediately when recognition or expiry warnings are disabled.
    var expiredDocuments: Set<Date> = []

    var recognitionWarning: String? {
        let policy = IntelligenceSettings.shared.policy
        let expiryWarnings: [String] = policy.warnExpired ? expiredDocuments.sorted().map { expiry in
            let date = expiry.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted,
                                                       timeZone: DocumentExpiry.calendar.timeZone))
            return loc("This document expired on \(date).")
        } : []
        let warnings = [warning].compactMap { $0 } + expiryWarnings
        return warnings.isEmpty ? nil : warnings.joined(separator: "\n")
    }

    /// Shown as an alert by the window.
    var presentedError: AppError?

    func present(_ error: any Error) {
        presentedError = AppError(error)
    }
}
