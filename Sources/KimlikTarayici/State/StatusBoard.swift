import Foundation
import KimlikCore

/// The one status line, the warning banner and the error alert, shared by every model.
@MainActor
@Observable
final class StatusBoard {
    var status = loc("Place the card on the glass 3–5 mm away from the edges and click “Scan Next”.")
    /// Shown in its own banner until the next scan, so later status messages cannot hide it.
    var warning: String?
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
