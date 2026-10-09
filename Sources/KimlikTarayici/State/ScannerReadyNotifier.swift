import AppKit
import KimlikCore
import UserNotifications

/// Tells the user when a scanner that switched itself off or went to sleep answers again: in the status line,
/// and with a notification while the app is in the background.
@MainActor
final class ScannerReadyNotifier {
    private let board: StatusBoard
    private var askedForPermission = false

    init(board: StatusBoard) {
        self.board = board
    }

    /// Asks for notification permission once, when the scanner first stops answering, which is when the
    /// notification becomes useful.
    func prepare() {
        guard !askedForPermission else { return }
        askedForPermission = true
        Task { _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) }
    }

    func scannerIsBack(name: String) {
        let message = loc("\(name) is ready to scan again.")
        board.status = message
        guard !NSApp.isActive else { return }
        let content = UNMutableNotificationContent()
        content.title = loc("Scanner Ready")
        content.body = message
        content.sound = .default
        let request = UNNotificationRequest(identifier: Self.notificationID, content: content, trigger: nil)
        Task { try? await UNUserNotificationCenter.current().add(request) }
    }

    /// One identifier, so a newer notification replaces an older one instead of piling up.
    private static let notificationID = "scanner-ready"
}
