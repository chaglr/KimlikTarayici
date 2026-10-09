import AppKit
import KimlikCore
import SwiftUI

/// Generic zoom/pan container.
///
/// - Pinch (trackpad), ⌘ or ⌥ + scroll wheel: zoom around the cursor. Plain scroll pans when zoomed.
/// - View menu ⌘+ / ⌘− / ⌘0 (see `ZoomRouter`): zoom in / out / actual size or fit, for the canvas the
///   pointer is or was last over.
/// - Double-click: toggles between fit and 3x around the click (600 dpi pixel size would exceed 8x).
/// - Dragging pans when zoomed. Cropping (if `onSelect` is set) is a plain drag at fit zoom and ⌥-drag when zoomed.
/// - `content` receives the size the whole content currently occupies; it is placed at the zoomed origin.
struct ZoomableCanvas<Content: View>: View {
    let contentSize: CGSize
    /// Changes whenever the content is replaced; resets the zoom.
    let resetToken: AnyHashable
    var onSelect: ((CGRect) -> Void)?
    @ViewBuilder let content: (CGSize) -> Content

    @State private var zoom = ZoomState()
    @State private var pinchBase: ZoomState?
    @State private var panBase: ZoomState?
    @State private var selection: CGRect?
    @State private var dragMode: DragMode?
    @State private var cursor: CGPoint?
    @State private var viewSize: CGSize = .zero
    @State private var routeID = UUID()
    @Environment(\.zoomRouter) private var router

    private enum DragMode { case pan, select }

    private var isHovering: Bool { cursor != nil }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let state = zoom.clamped(content: contentSize, in: size)
            let rect = state.zoomedRect(content: contentSize, in: size)
            ZStack(alignment: .topLeading) {
                content(rect.size)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                if let selection {
                    Rectangle()
                        .stroke(Theme.accent, lineWidth: 2)
                        .background(Theme.accent.opacity(0.14))
                        .frame(width: selection.width, height: selection.height)
                        .offset(x: selection.minX, y: selection.minY)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .onAppear { viewSize = size }
            .onChange(of: size) { _, new in viewSize = new }
            .onContinuousHover { phase in
                switch phase {
                case .active(let point):
                    if cursor == nil { registerZoomTarget() }
                    cursor = point
                case .ended: cursor = nil
                }
            }
            .gesture(dragGesture(size: size))
            .simultaneousGesture(pinchGesture(size: size))
            .simultaneousGesture(
                SpatialTapGesture(count: 2).onEnded { tap in
                    withAnimation(.easeOut(duration: 0.18)) {
                        zoom = state.isZoomed
                            ? ZoomState()
                            : state.zoomed(to: ZoomState.doubleClickScale, around: tap.location,
                                           content: contentSize, in: size)
                    }
                }
            )
            .overlay(alignment: .bottomTrailing) {
                if isHovering || state.isZoomed {
                    controls(state: state, size: size).padding(10).transition(.opacity)
                }
            }
            .overlay(alignment: .topLeading) {
                if state.isZoomed, onSelect != nil {
                    Text("⌥ basılı tutarak sürükleyin: kırp")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(.black.opacity(0.6), in: .capsule)
                        .padding(10)
                        .allowsHitTesting(false)
                }
            }
            .background(ScrollWheelZoom(isActive: isHovering) { event in handleScroll(event, size: size) })
            .animation(.easeOut(duration: 0.15), value: isHovering)
        }
        .onDisappear { router?.resign(routeID) }
        .onChange(of: resetToken) { _, _ in
            zoom = ZoomState()
            selection = nil
        }
    }

    // MARK: Gestures

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let current = zoom.clamped(content: contentSize, in: size)
                if dragMode == nil {
                    let optionHeld = NSEvent.modifierFlags.contains(.option)
                    if onSelect != nil, !current.isZoomed || optionHeld {
                        dragMode = .select
                    } else if current.isZoomed {
                        dragMode = .pan
                        panBase = current
                    } else {
                        return
                    }
                }
                switch dragMode {
                case .select:
                    let visible = current.zoomedRect(content: contentSize, in: size)
                    selection = CGRect(
                        x: min(value.startLocation.x, value.location.x),
                        y: min(value.startLocation.y, value.location.y),
                        width: abs(value.location.x - value.startLocation.x),
                        height: abs(value.location.y - value.startLocation.y)
                    ).intersection(visible).intersection(CGRect(origin: .zero, size: size))
                case .pan:
                    if let panBase { zoom = panBase.panned(by: value.translation, content: contentSize, in: size) }
                case nil:
                    break
                }
            }
            .onEnded { _ in
                defer { selection = nil; dragMode = nil; panBase = nil }
                guard dragMode == .select, let rect = selection, rect.width > 10, rect.height > 10 else { return }
                let current = zoom.clamped(content: contentSize, in: size)
                onSelect?(current.contentRect(fromView: rect, content: contentSize, in: size))
            }
    }

    private func pinchGesture(size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                if pinchBase == nil { pinchBase = zoom.clamped(content: contentSize, in: size) }
                guard let base = pinchBase else { return }
                let anchor = CGPoint(x: value.startAnchor.x * size.width, y: value.startAnchor.y * size.height)
                zoom = base.zoomed(to: base.scale * value.magnification, around: anchor, content: contentSize, in: size)
            }
            .onEnded { _ in pinchBase = nil }
    }

    // MARK: Scroll wheel and keyboard

    /// Returns true when the event was consumed.
    private func handleScroll(_ event: NSEvent, size: CGSize) -> Bool {
        let current = zoom.clamped(content: contentSize, in: size)
        let flags = event.modifierFlags
        if flags.contains(.command) || flags.contains(.option) {
            let delta = event.scrollingDeltaY == 0 ? event.scrollingDeltaX : event.scrollingDeltaY
            let speed: CGFloat = event.hasPreciseScrollingDeltas ? 0.01 : 0.06
            let point = cursor ?? CGPoint(x: size.width / 2, y: size.height / 2)
            zoom = current.zoomed(to: current.scale * exp(delta * speed), around: point, content: contentSize, in: size)
            return true
        }
        guard current.isZoomed else { return false }
        zoom = current.panned(
            by: CGSize(width: event.scrollingDeltaX, height: event.scrollingDeltaY), content: contentSize, in: size
        )
        return true
    }

    private func step(_ factor: CGFloat, size: CGSize) {
        let current = zoom.clamped(content: contentSize, in: size)
        let point = cursor ?? CGPoint(x: size.width / 2, y: size.height / 2)
        withAnimation(.easeOut(duration: 0.15)) {
            zoom = current.zoomed(to: current.scale * factor, around: point, content: contentSize, in: size)
        }
    }

    /// The View menu's zoom commands act on this canvas while it is the last one the pointer was over.
    private func registerZoomTarget() {
        router?.activate(ZoomRouter.Target(
            id: routeID,
            zoomIn: { step(1.5, size: viewSize) },
            zoomOut: { step(1 / 1.5, size: viewSize) },
            toggleActualSize: { toggleActualSize(size: viewSize) }
        ))
    }

    /// Fit when zoomed; otherwise one content pixel per point (at least 2x so the change is visible).
    private func toggleActualSize(size: CGSize) {
        let current = zoom.clamped(content: contentSize, in: size)
        let fit = ZoomState.fitRect(content: contentSize, in: size)
        let actual = max(contentSize.width / max(fit.width, 1), 2)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        withAnimation(.easeOut(duration: 0.18)) {
            zoom = current.isZoomed
                ? ZoomState()
                : current.zoomed(to: min(actual, ZoomState.maxScale), around: center, content: contentSize, in: size)
        }
    }

    // MARK: Controls

    private func controls(state: ZoomState, size: CGSize) -> some View {
        HStack(spacing: 2) {
            controlButton("minus", help: loc("Uzaklaştır (⌘−)")) { step(1 / 1.5, size: size) }
                .disabled(state.scale <= ZoomState.minScale)
            Text(Double(state.scale).formatted(.percent.precision(.fractionLength(0))))
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(Theme.accent)
                .frame(minWidth: 46)
            controlButton("plus", help: loc("Yakınlaştır (⌘+)")) { step(1.5, size: size) }
                .disabled(state.scale >= ZoomState.maxScale)
            controlButton("arrow.up.left.and.down.right.magnifyingglass", help: loc("Sığdır (⌘0)")) {
                withAnimation(.easeOut(duration: 0.18)) { zoom = ZoomState() }
            }
            .disabled(!state.isZoomed)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(.black.opacity(0.72), in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.surfaceStroke, lineWidth: 1))
    }

    private func controlButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textPrimary)
        .help(help)
    }
}

/// Observes scroll-wheel events while the pointer is over the owning view, without taking hits.
private struct ScrollWheelZoom: NSViewRepresentable {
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
