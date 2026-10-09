import Foundation

/// A per-launch private folder for temporary files (under the app's caches): leftovers from earlier launches
/// are removed at the first use, and the folder is removed when the app quits.
enum PrivateTemp {
    private static let root = URL.cachesDirectory.appending(path: "local.kimliktarayici/Tmp", directoryHint: .isDirectory)

    /// Created on first use; stale folders of earlier launches are deleted then.
    static let directory: URL = {
        let manager = FileManager.default
        try? manager.removeItem(at: root)
        let launch = root.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try? manager.createDirectory(
            at: launch, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        return launch
    }()

    /// Deletes this launch's temporary files, e.g. on quit.
    static func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }
}
