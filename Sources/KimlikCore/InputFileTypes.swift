import Foundation

/// File extensions accepted by the window's image/PDF drop destination.
public enum InputFileTypes {
    public static func accepts(_ url: URL) -> Bool {
        url.isFileURL && ["png", "jpg", "jpeg", "heic", "tif", "tiff", "pdf"].contains(url.pathExtension.lowercased())
    }

    /// What one drop or open keeps: regular files of an accepted type, each within `maxFileBytes`, at most `maxCount`.
    /// Folders, links and devices are skipped, so a named file that never ends (e.g. /dev/zero) is never read.
    public static func admitted(
        _ urls: [URL], maxCount: Int = InputLimits.maxFiles, maxFileBytes: Int = InputLimits.maxFileBytes
    ) -> [URL] {
        var result: [URL] = []
        for url in urls where accepts(url) && result.count < maxCount {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            guard values?.isRegularFile == true, let size = values?.fileSize, size <= maxFileBytes else { continue }
            result.append(url)
        }
        return result
    }
}
