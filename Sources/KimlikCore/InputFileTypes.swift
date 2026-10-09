import Foundation

/// File extensions accepted by the window's image/PDF drop destination.
public enum InputFileTypes {
    public static func accepts(_ url: URL) -> Bool {
        url.isFileURL && ["png", "jpg", "jpeg", "heic", "tif", "tiff", "pdf"].contains(url.pathExtension.lowercased())
    }
}
