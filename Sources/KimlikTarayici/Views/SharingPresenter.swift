import AppKit
import SwiftUI

/// Anchors the system sharing menu in the window; URLs stay alive until app termination.
struct SharingPresenter: NSViewRepresentable {
    @Binding var urls: [URL]

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard !urls.isEmpty else { return }
        let items = urls
        Task { @MainActor in
            urls = []
            NSSharingServicePicker(items: items).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
    }
}
