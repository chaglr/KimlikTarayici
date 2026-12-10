#if os(macOS)
import AppKit
import BeamScanCore
import SwiftUI

/// Generic zoom/pan container.
///
/// - Pinch (trackpad), ⌘ or ⌥ + scroll wheel: zoom around the cursor. Plain scroll pans when zoomed.
/// - View menu ⌘+ / ⌘− / ⌘0 (see `ZoomRouter`): zoom in / out / actual size or fit, for the canvas the
///   pointer is or was last over.
/// - Double-click: toggles between fit and 3x around the click (600 dpi pixel size would exceed 8x).
/// - Dragging pans when zoomed. Cropping (if `onSelect` is set) is a plain drag at fit zoom and ⌥-drag when zoomed.
/// - Keyboard (the canvas is focusable): arrows move the crop rectangle, ⇧ + arrows resize it (⌥ for fine steps),
///   Return applies and Escape cancels. VoiceOver gets the same operations as named actions.
/// - `content` receives the size the whole content currently occupies; it is placed at the zoomed origin.
struct ZoomableCanvas<Content: View>: View {
    let contentSize: CGSize
    /// Changes whenever the content is replaced; resets the zoom.
    let resetToken: AnyHashable
    var onSelect: ((CGRect) -> Void)?
    /// Describes a crop rectangle in content coordinates for VoiceOver; defaults to percentages of the content.
    var describeSelection: ((CGRect) -> String)?
    /// VoiceOver names of the apply and cancel actions for a keyboard selection.
    var applyActionName = loc("Apply Crop")
    var cancelActionName = loc("Cancel Crop")
    @ViewBuilder let content: (CGSize) -> Content

    @State private var zoom = ZoomState()
    @State private var pinchBase: ZoomState?
    @State private var panBase: ZoomState?
    @State private var selection: CGRect?
    @State private var dragMode: DragMode?
    @State private var cursor: CGPoint?
    @State private var viewSize: CGSize = .zero
    @State private var routeID = UUID()
    /// Keyboard-driven crop rectangle in normalized (0...1) content coordinates; nil while inactive.
    @State private var keyboardCrop: KeyboardCrop?
    @FocusState private var isFocused: Bool
    @Environment(\.zoomRouter) private var router

    private enum DragMode { case pan, select }

    private var isHovering: Bool { cursor != nil }
    private let hintOption: LocalizedStringKey = "Hold ⌥ and drag to crop"
    private let hintKeyboard: LocalizedStringKey = "Return applies the crop, Escape cancels"

    /// Spoken description of the keyboard crop rectangle.
    private var cropDescription: String {
        guard let crop = keyboardCrop else { return loc("No crop selection") }
        if let describeSelection { return describeSelection(crop.contentRect(in: contentSize)) }
        return crop.percentDescription
    }

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let state = zoom.clamped(content: contentSize, in: size)
            let rect = state.zoomedRect(content: contentSize, in: size)
            ZStack(alignment: .topLeading) {
                content(rect.size)
                    .frame(width: rect.width, height: rect.height)
                    .offset(x: rect.minX, y: rect.minY)
                if let crop = keyboardCrop {
                    let corner = state.viewPoint(
                        fromContent: crop.contentRect(in: contentSize).origin, content: contentSize, in: size
                    )
                    Rectangle()
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2, dash: [6, 3]))
                        .background(Theme.accent.opacity(0.14))
                        .frame(width: crop.rect.width * rect.width, height: crop.rect.height * rect.height)
                        .offset(x: corner.x, y: corner.y)
                }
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
            .modifier(KeyboardCropSupport(
                isFocused: $isFocused, value: cropDescription,
                onKey: { handleKey($0) }, onFocus: { registerZoomTarget() },
                actions: { cropAccessibilityActions }
            ))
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
                    Text(keyboardCrop == nil ? hintOption : hintKeyboard)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .themeGlass(in: .capsule)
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
            keyboardCrop = nil
        }
    }

    // MARK: Gestures

    private func dragGesture(size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let current = zoom.clamped(content: contentSize, in: size)
                if dragMode == nil {
                    isFocused = true
                    let optionHeld = NSEvent.modifierFlags.contains(.option)
                    if onSelect != nil, !current.isZoomed || optionHeld {
                        dragMode = .select
                        keyboardCrop = nil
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

    // MARK: Scroll wheel and zoom commands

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

    /// The View menu's zoom commands act on this canvas while it has keyboard focus or was last under the pointer.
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
            controlButton("minus", label: loc("Zoom Out"), help: loc("Zoom Out (⌘−)")) { step(1 / 1.5, size: size) }
                .disabled(state.scale <= ZoomState.minScale)
            Text(Double(state.scale).formatted(.percent.precision(.fractionLength(0))))
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(minWidth: 46)
            controlButton("plus", label: loc("Zoom In"), help: loc("Zoom In (⌘+)")) { step(1.5, size: size) }
                .disabled(state.scale >= ZoomState.maxScale)
            controlButton(
                "arrow.up.left.and.down.right.magnifyingglass", label: loc("Zoom to Fit"), help: loc("Zoom to Fit (⌘0)")
            ) {
                withAnimation(.easeOut(duration: 0.18)) { zoom = ZoomState() }
            }
            .disabled(!state.isZoomed)
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .glassEffect(.regular, in: .capsule)
    }

    private func controlButton(_ symbol: String, label: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.textPrimary)
        .help(help)
        .accessibilityLabel(label)
    }
}

extension ZoomableCanvas {
    // MARK: Keyboard and accessibility crop

    private func adjustCrop(_ adjustment: CropAdjustment, fine: Bool = false) {
        keyboardCrop = (keyboardCrop ?? KeyboardCrop()).adjusted(adjustment, fine: fine)
    }

    private func applyKeyboardCrop() {
        guard let crop = keyboardCrop else { return }
        keyboardCrop = nil
        onSelect?(crop.contentRect(in: contentSize))
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        guard onSelect != nil, press.modifiers.isDisjoint(with: [.command, .control]) else { return .ignored }
        let shift = press.modifiers.contains(.shift)
        let fine = press.modifiers.contains(.option)
        let adjustment: CropAdjustment
        switch press.key {
        case .leftArrow: adjustment = shift ? .narrower : .moveLeft
        case .rightArrow: adjustment = shift ? .wider : .moveRight
        case .upArrow: adjustment = shift ? .shorter : .moveUp
        case .downArrow: adjustment = shift ? .taller : .moveDown
        case .return:
            guard keyboardCrop != nil else { return .ignored }
            applyKeyboardCrop()
            return .handled
        case .escape:
            guard keyboardCrop != nil else { return .ignored }
            keyboardCrop = nil
            return .handled
        default: return .ignored
        }
        adjustCrop(adjustment, fine: fine)
        return .handled
    }

    @ViewBuilder private var cropAccessibilityActions: some View {
        if onSelect != nil {
            Button(loc("Move Left")) { adjustCrop(.moveLeft) }
            Button(loc("Move Right")) { adjustCrop(.moveRight) }
            Button(loc("Move Up")) { adjustCrop(.moveUp) }
            Button(loc("Move Down")) { adjustCrop(.moveDown) }
            Button(loc("Make Wider")) { adjustCrop(.wider) }
            Button(loc("Make Narrower")) { adjustCrop(.narrower) }
            Button(loc("Make Taller")) { adjustCrop(.taller) }
            Button(loc("Make Shorter")) { adjustCrop(.shorter) }
            if keyboardCrop != nil {
                Button(applyActionName) { applyKeyboardCrop() }
                Button(cancelActionName) { keyboardCrop = nil }
            }
        }
    }
}
#endif
