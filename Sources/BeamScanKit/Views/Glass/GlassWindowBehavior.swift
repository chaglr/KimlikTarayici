import BeamScanCore
import SwiftUI

/// What the window does besides drawing: lifecycle, the guide, file panels, the drop target, sharing, and the scene
/// values the menu commands read. It mirrors `ContentView` on purpose, as a separate copy, so the classic interface
/// stays untouched; fold the two together when the classic one is retired. The batch save sheets are left out: the
/// glass interface saves a batch as one PDF and offers the options in its output sheet.
struct GlassWindowBehavior: ViewModifier {
    @Environment(AppState.self) private var state
    @Environment(GuideState.self) private var guide
    @AppStorage("hasShownFirstRunGuide") private var hasShownGuide = false
    @Environment(\.undoManager) private var undoManager
    @State private var isDropTargeted = false
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @State private var zoomRouter = ZoomRouter()
    #endif

    func body(content: Content) -> some View {
        menuValues(content)
            .onReceive(NotificationCenter.default.publisher(for: Platform.willTerminate)) { _ in
                cancelScanBeforeQuit()
                PrivateTemp.removeAll()
            }
            .onReceive(NotificationCenter.default.publisher(for: Platform.didResignActive)) { _ in
                state.connection.printer.isInactive = true
            }
            .onReceive(NotificationCenter.default.publisher(for: Platform.didBecomeActive)) { _ in
                state.connection.printer.isInactive = false
            }
            #if os(iOS)
            // Only the background: Control Center or a call banner make the app inactive and must not stop a scan.
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { state.scanner.cancelForBackground() }
            }
            // The Mac anchors the sharing menu on its Share button.
            .background(SharingPresenter(urls: Bindable(state).shareURLs))
            #endif
            .task {
                if !hasShownGuide {
                    guide.isPresented = true
                    hasShownGuide = true
                }
                ImageProcessor.shared.warmUpTextRecognition()
                state.connection.start()
            }
            .sheet(isPresented: Bindable(guide).isPresented) { GuideView() }
            .task(id: state.connection.refreshKey) { await state.refreshCapabilities() }
            .onChange(of: state.connection.discovery.scanners) {
                state.connection.adoptDiscoveredScanner()
            }
            .disabled(state.isImporting)
            .filePanels()
            .dropDestination(for: URL.self) { urls, _ in
                if let refusal = AppState.dropRefusal(urls, acceptsDrops: state.acceptsDrops) {
                    // The glass window shows the warning line, not the status line, while idle.
                    state.board.warning = refusal
                    return false
                }
                state.startImport(urls.filter(InputFileTypes.accepts))
                return true
            } isTargeted: { isDropTargeted = $0 }
            .overlay {
                // The system's own empty-state view says where a dropped file goes.
                if isDropTargeted, state.acceptsDrops {
                    ContentUnavailableView("From File", systemImage: "square.and.arrow.down")
                        .glassEffect(.regular, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(GlassMetrics.margin)
                        .allowsHitTesting(false)
                }
            }
            .modifier(ClearAllConfirmation())
    }

    /// What the Mac's menu commands read from the focused scene; iOS has no menu bar.
    @ViewBuilder
    private func menuValues(_ content: Content) -> some View {
        #if os(macOS)
        content
            .environment(\.zoomRouter, zoomRouter)
            .focusedSceneValue(\.appState, state)
            .focusedSceneValue(\.zoomRouter, zoomRouter)
            .focusedSceneValue(\.deleteSelection, SelectionDeletion(
                // ID Cards here show no selection, so the deck's (classic) selected card must not be deleted unseen;
                // the card focus deletes its own card instead. Photos and pages show theirs.
                enabled: state.canDeleteSelection && !state.scanMode.usesCards,
                action: { state.deleteSelection(undoManager: undoManager) }
            ))
        #else
        content
        #endif
    }

    /// Quitting during a scan: cancel it and give the scanner up to a second to delete the job.
    private func cancelScanBeforeQuit() {
        guard state.scanner.isScanning else { return }
        state.scanner.cancel()
        let deadline = Date.now.addingTimeInterval(1)
        while state.scanner.isScanning, Date.now < deadline {
            RunLoop.current.run(mode: .default, before: Date.now.addingTimeInterval(0.02))
        }
    }
}

/// Confirms "Clear All" (File menu, or the step button's menu in the glass interface) before anything is removed.
struct ClearAllConfirmation: ViewModifier {
    @Environment(AppState.self) private var state
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        let title = Text(verbatim: loc("Clear all scans?"))
        #if os(macOS)
        content.confirmationDialog(title, isPresented: Bindable(state).confirmsClearAll) { actions } message: { message }
        #else
        // Opened from a menu, a confirmation dialog is a popover on iPhone, which drops its title and Cancel.
        content.alert(title, isPresented: Bindable(state).confirmsClearAll) { actions } message: { message }
        #endif
    }

    @ViewBuilder private var actions: some View {
        Button(loc("Clear All"), role: .destructive) { state.clearAll(undoManager: undoManager) }
        Button("Cancel", role: .cancel) {}
    }

    private var message: Text {
        Text(verbatim: loc(
            "All ID cards, photos and document pages are removed, and the app’s temporary files are deleted. This cannot be undone."
        ))
    }
}

#if os(macOS)
/// Mac dials own their offset so pointer, scroll and keyboard input all use the same slide.
struct GlassMacWheel<Value: Hashable, Item: View>: View {
    let values: [Value]
    @Binding var selection: Value
    let cell: CGFloat
    let picked: () -> Void
    let moving: () -> Void
    @ViewBuilder let item: (Value) -> Item
    let takesKeys: Bool
    let confirmed: () -> Void
    /// A click (not a drag, scroll or arrow key) settled a new value: the user chose it, no more steps follow.
    var clicked: () -> Void = {}
    /// Reachable with Tab (Full Keyboard Access) and shows the system focus ring, without taking the keys on its own.
    var tabbable = false
    /// The values stay put and the lens slides to the chosen one, for a wheel whose values all fit (the type switch):
    /// a centred wheel left an empty slot at either end and hid the third kind.
    var lensMoves = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var focused: Bool
    @State private var index = 0
    /// True from the first touch until the chosen value is handed over; otherwise the wheel shows the selection itself,
    /// so it can never open on a stale slot (it opened on the first value after a launch while the list loaded).
    @State private var interacting = false
    @State private var delta: CGFloat = 0
    @State private var hovering = false
    @State private var dragging = false
    @State private var scrolling = false
    @State private var settling: Task<Void, Never>?
    @State private var scrollEnd: Task<Void, Never>?

    var body: some View {
        GeometryReader { geometry in
            let edge = GlassWheelStep.fade(width: geometry.size.width, cell: cell)
            track(size: geometry.size)
                // The values not chosen are faint and frosted, as if behind misted glass, on the type switch and the
                // dpi wheel alike (owner: active and inactive looked alike); the lens shows the chosen one sharp.
                .foregroundStyle(.tertiary)
                .blur(radius: 1.2)
                // Only whole neighbours show: past them it is clear (the dpi wheel showed a "0" and a "6" cut in half).
                .mask(LinearGradient(stops: [
                    .init(color: .clear, location: 0), .init(color: .clear, location: edge.clear),
                    .init(color: .black, location: edge.solid), .init(color: .black, location: 1 - edge.solid),
                    .init(color: .clear, location: 1 - edge.clear), .init(color: .clear, location: 1)
                ], startPoint: .leading, endPoint: .trailing))
                // Nothing under the lens: its glass mirrored the faint values at its rims (owner saw a flipped name).
                .mask {
                    Rectangle().overlay {
                        Capsule().frame(width: lensWidth, height: geometry.size.height - lensInset)
                            .offset(x: lensOffset).blendMode(.destinationOut)
                    }
                    .compositingGroup()
                }
                .overlay {
                    Capsule().fill(.clear)
                        .frame(width: lensWidth, height: geometry.size.height - lensInset)
                        .glassEffect(.clear, in: .capsule)
                        .overlay {
                            // Redraw the track above the glass, clipped to the lens wherever the lens stands.
                            track(size: geometry.size).foregroundStyle(.primary)
                                .offset(x: -lensOffset)
                                .frame(width: lensWidth, height: geometry.size.height - lensInset)
                                .clipShape(Capsule())
                        }
                        .offset(x: lensOffset)
                        .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        guard isEnabled else { return }
                        if !dragging { begin(); scrolling = false; dragging = true }
                        // A moving lens is dragged itself: rightwards goes to later values, the track's opposite.
                        delta = lensMoves ? -drag.translation.width : drag.translation.width
                    }
                    .onEnded { drag in
                        guard isEnabled else { return }
                        dragging = false
                        let target = GlassWheelStep.target(index: index, delta: lensMoves ? -drag.translation.width
                                                           : drag.translation.width, cell: cell, count: values.count,
                                                          press: drag.location.x - geometry.size.width / 2 - lensOffset)
                        if abs(drag.translation.width) < 4, target == index {
                            delta = 0
                            interacting = false
                            confirmed()
                        } else { slide(to: target, byClick: abs(drag.translation.width) < 4) }
                    })
                .onContinuousHover { phase in
                    switch phase {
                    case .active: hovering = true
                    case .ended:
                        hovering = false
                        if scrolling { slide(to: target) }
                    }
                }
                .background {
                    if hovering, isEnabled {
                        ScrollWheelZoom(isActive: true) { event in
                            guard !dragging else { return false }
                            scroll(event)
                            return true
                        }
                    }
                }
        }
        .clipped()
        // A change from outside (menu, Cmd-1/2/3, an import, accessibility) slides like a pick on the wheel; after a
        // drag the wheel already stands there, so this adds no motion.
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: selection)
        .focusable(takesKeys || tabbable)
        .focused($focused)
        .focusEffectDisabled(!tabbable)
        .onKeyPress(.leftArrow) { step(-1); return .handled }
        .onKeyPress(.rightArrow) { step(1); return .handled }
        .onKeyPress(.return) { confirmed(); return .handled }
        .onKeyPress(.escape) { confirmed(); return .handled }
        .onAppear { if takesKeys { focused = true } }
        .onChange(of: focused) { _, isFocused in if takesKeys, !isFocused { confirmed() } }
        .onChange(of: selection, initial: true) { _, _ in reset() }
        .onChange(of: values) { _, _ in reset() }
        .onDisappear { settling?.cancel(); scrollEnd?.cancel() }
    }

    private var shownIndex: Int { interacting ? index : (values.firstIndex(of: selection) ?? index) }

    private var target: Int {
        GlassWheelStep.target(index: shownIndex, delta: delta, cell: cell, count: values.count)
    }

    /// The drag or scroll as shown: past the first or last value it stretches only a little (see `GlassWheelStep.shown`).
    private var shift: CGFloat {
        GlassWheelStep.shown(delta: delta, index: shownIndex, count: values.count, cell: cell)
    }

    private func track(size: CGSize) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(values.enumerated()), id: \.element) { slot, value in
                let distance = abs(CGFloat(slot - shownIndex) * cell + shift)
                item(value)
                    // A moving lens is the highlight itself; growing the named item would push it past the lens.
                    .scaleEffect(reduceMotion || lensMoves ? 1 : 1 + 0.2 * max(0, 1 - distance / cell))
                    .frame(width: cell, height: size.height)
            }
        }
        .offset(x: lensMoves ? -middle : -CGFloat(shownIndex) * cell + shift)
        .frame(width: size.width, height: size.height, alignment: .leading)
        .offset(x: (size.width - cell) / 2)
    }

    /// The lens is a whole slot wide on a wheel; a moving lens keeps the same quarter-step inset on its sides as above and
    /// below, so at the outer ends its rim does not sit on the track's rim (review: a doubled dark edge there).
    private var lensWidth: CGFloat { lensMoves ? cell - GlassMetrics.unit / 4 : cell }
    /// How much lower than the wheel the lens is: one grid step on a wheel; a moving lens fills the track but for a
    /// quarter step, so it reads as a large pill.
    private var lensInset: CGFloat { lensMoves ? GlassMetrics.unit / 4 : GlassMetrics.unit }

    /// How far the middle slot lies from the first, when the track stays put.
    private var middle: CGFloat { CGFloat(values.count - 1) / 2 * cell }

    /// Where the lens stands from the wheel's centre: always 0 on a wheel, the chosen slot when the lens moves.
    private var lensOffset: CGFloat { lensMoves ? CGFloat(shownIndex) * cell - shift - middle : 0 }

    private func begin() {
        if !interacting {
            index = values.firstIndex(of: selection) ?? index
            interacting = true
        }
        settling?.cancel()
        scrollEnd?.cancel()
        moving()
    }

    private func step(_ amount: Int) {
        guard isEnabled, !values.isEmpty else { return }
        begin()
        slide(to: min(max(target + amount, 0), values.count - 1))
    }

    private func slide(to target: Int, byClick: Bool = false) {
        scrollEnd?.cancel()
        settling?.cancel()
        scrolling = false
        guard values.indices.contains(target) else { return }
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.3)) {
            index = target
            delta = 0
        }
        settling = Task {
            if !reduceMotion {
                do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            }
            guard !Task.isCancelled, values.indices.contains(index) else { return }
            selection = values[index]
            interacting = false
            picked()
            if byClick { clicked() }
        }
    }

    private func scroll(_ event: NSEvent) {
        begin()
        scrolling = true
        delta += event.scrollingDeltaX == 0 ? event.scrollingDeltaY : event.scrollingDeltaX
        if event.momentumPhase.contains(.ended) || event.phase.contains(.cancelled) {
            slide(to: target)
        } else if event.phase.contains(.ended) || (event.phase.isEmpty && event.momentumPhase.isEmpty) {
            // Let momentum begin before snapping; ordinary mouse wheels have no end phase.
            scrollEnd = Task {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                slide(to: target)
            }
        }
    }

    private func reset() {
        interacting = false
        settling?.cancel()
        scrollEnd?.cancel()
        scrolling = false
        index = values.firstIndex(of: selection) ?? 0
        delta = 0
    }
}
#endif

/// Positive pointer deltas move toward earlier values; a short press chooses its slot instead.
enum GlassWheelStep: Sendable {
    static func target(index: Int, delta: CGFloat, cell: CGFloat, count: Int, press: CGFloat? = nil) -> Int {
        guard count > 0, cell > 0 else { return 0 }
        let steps = abs(delta) < 4 ? (press.map { $0 / cell } ?? -delta / cell) : -delta / cell
        return min(max(index + Int(steps.rounded()), 0), count - 1)
    }

    /// Where a wheel `width` wide with `cell` slots fades out, as fractions of its width from each end: clear up to the
    /// outer edge of the centred value's neighbours, then solid a quarter cell further in.
    static func fade(width: CGFloat, cell: CGFloat) -> (clear: CGFloat, solid: CGFloat) {
        guard width > 0 else { return (0, 0) }
        let clear = max(0, (width / 2 - 1.5 * cell) / width)
        return (clear, min(0.5, clear + cell / 4 / width))
    }

    /// The shift actually drawn for a drag or scroll of `delta`: free between the first and the last value, and past
    /// either end the system's rubber band, the further the less and never a whole slot, so it springs back on release.
    static func shown(delta: CGFloat, index: Int, count: Int, cell: CGFloat) -> CGFloat {
        guard count > 0, cell > 0 else { return 0 }
        // A positive delta moves towards earlier values: room up to the first, and down to the last.
        let towardFirst = CGFloat(index) * cell, towardLast = -CGFloat(count - 1 - index) * cell
        func band(_ over: CGFloat) -> CGFloat { (1 - 1 / (over * 0.55 / cell + 1)) * cell }
        if delta > towardFirst { return towardFirst + band(delta - towardFirst) }
        if delta < towardLast { return towardLast - band(towardLast - delta) }
        return delta
    }
}
