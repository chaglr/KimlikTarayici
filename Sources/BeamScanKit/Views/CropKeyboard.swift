#if os(macOS)
import AppKit
#endif
import BeamScanCore
import SwiftUI

/// One keyboard / VoiceOver step applied to the crop rectangle.
enum CropAdjustment: CaseIterable {
    case moveLeft, moveRight, moveUp, moveDown, wider, narrower, taller, shorter

    /// Direction of the change as (dx, dy) unit steps.
    var delta: CGPoint {
        switch self {
        case .moveLeft: CGPoint(x: -1, y: 0)
        case .moveRight: CGPoint(x: 1, y: 0)
        case .moveUp: CGPoint(x: 0, y: -1)
        case .moveDown: CGPoint(x: 0, y: 1)
        case .wider: CGPoint(x: 1, y: 0)
        case .narrower: CGPoint(x: -1, y: 0)
        case .taller: CGPoint(x: 0, y: 1)
        case .shorter: CGPoint(x: 0, y: -1)
        }
    }

    var resizes: Bool {
        switch self {
        case .wider, .narrower, .taller, .shorter: true
        default: false
        }
    }
}

#if os(macOS)
/// Focus, key handling and VoiceOver exposure for the crop canvas (split out to keep its `body` type-checkable).
struct KeyboardCropSupport<Actions: View>: ViewModifier {
    var isFocused: FocusState<Bool>.Binding
    let value: String
    let onKey: (KeyPress) -> KeyPress.Result
    let onFocus: () -> Void
    @ViewBuilder let actions: () -> Actions

    func body(content: Content) -> some View {
        content
            .focusable()
            .focused(isFocused)
            .onKeyPress(phases: [.down, .repeat], action: onKey)
            .onChange(of: isFocused.wrappedValue) { _, focused in
                if focused { onFocus() }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(loc("Scanned image"))
            .accessibilityValue(value)
            .accessibilityAddTraits(.isImage)
            .accessibilityActions { actions() }
    }
}

#endif

/// Crop rectangle driven by the keyboard, in normalized (0...1) content coordinates, top-left origin.
struct KeyboardCrop: Equatable, Sendable {
    static let coarseStep: CGFloat = 0.01
    static let fineStep: CGFloat = 0.001
    static let minSide: CGFloat = 0.02

    var rect = CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5)

    func adjusted(_ adjustment: CropAdjustment, fine: Bool) -> KeyboardCrop {
        var next = self
        let amount = fine ? Self.fineStep : Self.coarseStep
        let delta = adjustment.delta
        if adjustment.resizes {
            next.rect.size.width = min(max(rect.width + delta.x * amount, Self.minSide), 1 - rect.minX)
            next.rect.size.height = min(max(rect.height + delta.y * amount, Self.minSide), 1 - rect.minY)
        } else {
            next.rect.origin.x = min(max(rect.minX + delta.x * amount, 0), 1 - rect.width)
            next.rect.origin.y = min(max(rect.minY + delta.y * amount, 0), 1 - rect.height)
        }
        return next
    }

    func contentRect(in content: CGSize) -> CGRect {
        CGRect(
            x: rect.minX * content.width, y: rect.minY * content.height,
            width: rect.width * content.width, height: rect.height * content.height
        )
    }

    /// Spoken description in percent of the content, used when the caller has no physical units.
    var percentDescription: String {
        let percent = { (value: CGFloat) in Double(value).formatted(.percent.precision(.fractionLength(0))) }
        let (left, top, width, height) = (percent(rect.minX), percent(rect.minY), percent(rect.width), percent(rect.height))
        return loc("Crop area: \(left) from left, \(top) from top, \(width) wide, \(height) tall")
    }
}

#if os(macOS)
/// Observes scroll-wheel events while the pointer is over the owning view, without taking hits.
struct ScrollWheelZoom: NSViewRepresentable {
    let isActive: Bool
    let handler: @MainActor (NSEvent) -> Bool

    func makeNSView(context: Context) -> Monitor { Monitor() }

    func updateNSView(_ view: Monitor, context: Context) {
        view.isActive = isActive
        view.handler = handler
    }

    @MainActor final class Monitor: NSView {
        var isActive = false
        var handler: (@MainActor (NSEvent) -> Bool)?
        /// Only touched on the main thread; `nonisolated(unsafe)` lets the plain deinit read it.
        nonisolated(unsafe) private var token: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            removeMonitor()
            guard window != nil else { return }
            token = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                nonisolated(unsafe) let captured = event
                let consumed = MainActor.assumeIsolated {
                    guard let self, self.isActive, captured.window === self.window else { return false }
                    return self.handler?(captured) == true
                }
                return consumed ? nil : event
            }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        private func removeMonitor() {
            if let token { NSEvent.removeMonitor(token) }
            token = nil
        }

        // A plain deinit: AppKit releases views on the main thread, and an `isolated deinit` on an NSView
        // subclass corrupted the main thread's executor tracking (crashes in MainActor checks during hit-testing).
        deinit {
            if let token { NSEvent.removeMonitor(token) }
        }
    }
}
#endif
