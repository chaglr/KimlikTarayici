import Darwin
import Foundation
import BeamScanCore

/// A per-launch private folder for temporary files (under the app's caches), named after this process's ID.
/// Folders left behind by launches that are no longer running are removed at the first use; folders of other
/// instances that are still running are kept. This launch's folder is removed when the app quits.
enum PrivateTemp {
    private static let root = URL.cachesDirectory.appending(path: "\(AppIdentity.prefix)/Tmp", directoryHint: .isDirectory)

    /// Created on first use; stale folders of earlier launches are deleted then.
    static let directory: URL = {
        let manager = FileManager.default
        let own = getpid()
        removeStaleFolders(except: own)
        let launch = root.appending(path: String(own), directoryHint: .isDirectory)
        // A folder with this ID can only be left over from an earlier launch that had the same process ID.
        try? manager.removeItem(at: launch)
        try? manager.createDirectory(
            at: launch, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
        )
        return launch
    }()

    /// Deletes this launch's temporary files, e.g. on quit.
    static func removeAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    /// Clear All: deletes everything inside `folder` except `keeping` (a share folder a sharing service may still
    /// read). The folder itself stays, since `directory` is created only once per launch.
    static func removeContents(of folder: URL = directory, keeping: URL? = nil) {
        let manager = FileManager.default
        let kept = keeping?.standardizedFileURL
        let items = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        for item in items where item.standardizedFileURL != kept { try? manager.removeItem(at: item) }
    }

    /// Removes folders whose owning process has ended, and folders not named after a process ID (older versions).
    private static func removeStaleFolders(except own: pid_t) {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: root.path(percentEncoded: false)) else { return }
        for name in names {
            if let pid = pid_t(name), pid == own || isRunning(pid) { continue }
            try? manager.removeItem(at: root.appending(path: name))
        }
    }

    /// Signal 0 only checks that the process exists; EPERM means it exists but belongs to another user.
    private static func isRunning(_ pid: pid_t) -> Bool {
        guard pid > 0 else { return false }
        return kill(pid, 0) == 0 || errno == EPERM
    }
}
