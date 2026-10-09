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

    func present(_ error: any Error) {
        presentedError = AppError(error)
    }
}
