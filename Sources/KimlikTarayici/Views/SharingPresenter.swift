import SwiftUI

#if canImport(AppKit)
import AppKit
#else
import UIKit
#endif

#if canImport(AppKit)
/// Anchors the system sharing menu in the window. Each share's files sit in their own folder under `PrivateTemp`.
/// The folder is removed when the picker is dismissed, when the chosen service finishes or fails, when the next share
/// starts, or at quit.
struct SharingPresenter: NSViewRepresentable {
    @Binding var urls: [URL]

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard !urls.isEmpty else { return }
        let items = urls
        let coordinator = context.coordinator
        Task { @MainActor in
            urls = []
            coordinator.present(items, relativeTo: view)
        }
    }

    /// Owns the active picker and the share folder to remove. The picker holds its delegate weakly, so this
    /// coordinator (kept alive by SwiftUI) also serves as the delegate for the picker and the chosen service.
    @MainActor
    final class Coordinator: NSObject, @preconcurrency NSSharingServicePickerDelegate,
        NSSharingServiceDelegate {
        private var picker: NSSharingServicePicker?
        private var folder: URL?

        func present(_ items: [URL], relativeTo view: NSView) {
            removeFolder()
            let picker = NSSharingServicePicker(items: items)
            picker.delegate = self
            self.picker = picker
            folder = Self.shareFolder(for: items)
            picker.show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }

        func sharingServicePicker(_ sharingServicePicker: NSSharingServicePicker, didChoose service: NSSharingService?) {
            // Keep the files when a service was chosen: the sharing extensions read them after the picker opens,
            // and removing them here left the service list empty. They are removed when it finishes, on the next
            // share or at quit. A dismissed picker needs them no longer.
            if service == nil { removeFolder() }
        }

        func sharingServicePicker(
            _ sharingServicePicker: NSSharingServicePicker, delegateFor sharingService: NSSharingService
        ) -> NSSharingServiceDelegate? {
            self
        }

        func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
            removeFolder()
        }

        func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
            removeFolder()
        }

        private func removeFolder() {
            guard let folder else { return }
            self.folder = nil
            try? FileManager.default.removeItem(at: folder)
        }

        /// The share folder holding these files, but only if it is a direct child of `PrivateTemp`.
        /// Anything else is never removed.
        private static func shareFolder(for urls: [URL]) -> URL? {
            let parents = Set(urls.map { $0.deletingLastPathComponent().standardizedFileURL })
            guard parents.count == 1, let folder = parents.first else { return nil }
            let root = PrivateTemp.directory.standardizedFileURL
            return folder.deletingLastPathComponent() == root ? folder : nil
        }
    }
}
#else
/// Presents the system share sheet. Each share's files sit in their own folder under `PrivateTemp`; the folder is
/// removed when the sheet closes.
struct SharingPresenter: UIViewRepresentable {
    @Binding var urls: [URL]

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ view: UIView, context: Context) {
        guard !urls.isEmpty else { return }
        let items = urls
        Task { @MainActor in
            urls = []
            let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = view
            sheet.completionWithItemsHandler = { _, _, _, _ in
                let folders = Set(items.map { $0.deletingLastPathComponent().standardizedFileURL })
                for folder in folders where folder.deletingLastPathComponent() == PrivateTemp.directory.standardizedFileURL {
                    try? FileManager.default.removeItem(at: folder)
                }
            }
            Self.topController(of: view)?.present(sheet, animated: true)
        }
    }

    @MainActor
    private static func topController(of view: UIView) -> UIViewController? {
        var controller = view.window?.rootViewController
        while let presented = controller?.presentedViewController { controller = presented }
        return controller
    }
}
#endif
