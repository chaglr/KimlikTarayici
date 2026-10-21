import Foundation
import KimlikCore

/// The one status line, the warning banner and the error alert, shared by every model.
@MainActor
@Observable
final class StatusBoard {
    /// What Single mode says before the first scan; shown again when the user comes back from another mode.
    static var singleHint: String { loc("Place the card on the glass 3–5 mm away from the edges and click “Scan Next”.") }
    var status = StatusBoard.singleHint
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

    /// Shown while a batch card's back was recognised as another document type than its front.
    static var pairingWarning: String {
        loc("The back's document type differs from the front's. Check the batch pairing.")
    }

    func present(_ error: any Error) {
        presentedError = AppError(error)
    }
}
