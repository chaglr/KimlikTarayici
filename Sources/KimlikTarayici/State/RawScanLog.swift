import Foundation
import KimlikCore

/// Keeps the scanner's own images of the last few batch passes, for finding out why a card was missed or cut wrong.
/// Off by default, since the files hold ID cards; turned on in a debug build with
/// `defaults write local.kimliktarayici.app saveRawScans -bool YES`. A release build never saves.
enum RawScanLog {
    static let root = URL.cachesDirectory.appending(path: "\(AppIdentity.prefix)/RawScans", directoryHint: .isDirectory)
    /// Older passes are deleted, so ID images do not pile up.
    static let kept = 3

    /// Writes the preview, the card outlines found on it (preview pixels) and the full scan as the scanner sent it,
    /// in a new folder per pass. A failed write only loses the debugging copy, so errors are ignored.
    static func save(pass: String, preview: ScanImage, rects: [CGRect], scan: Data) {
        #if DEBUG
        guard UserDefaults.standard.bool(for: .saveRawScans) else { return }
        #else
        return
        #endif
        Task.detached(priority: .utility) {
            let manager = FileManager.default
            let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
                .replacingOccurrences(of: ":", with: "")
            let folder = root.appending(path: "\(stamp) \(pass)", directoryHint: .isDirectory)
            try? manager.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try? preview.jpegData(quality: 1)?.write(to: folder.appending(path: "preview.jpg"))
            let info: [String: Any] = ["previewDPI": preview.dpi, "cards": rects.map { [$0.minX, $0.minY, $0.width, $0.height] }]
            try? JSONSerialization.data(withJSONObject: info, options: [.prettyPrinted])
                .write(to: folder.appending(path: "cards.json"))
            try? scan.write(to: folder.appending(path: "scan.\(fileExtension(of: scan))"))
            let folders = (try? manager.contentsOfDirectory(atPath: root.path(percentEncoded: false)))?.sorted() ?? []
            for name in folders.dropLast(kept) { try? manager.removeItem(at: root.appending(path: name)) }
        }
    }

    static func fileExtension(of data: Data) -> String {
        if data.starts(with: [0xFF, 0xD8]) { return "jpg" }
        if data.starts(with: Array("%PDF".utf8)) { return "pdf" }
        if data.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        return "bin"
    }
}
