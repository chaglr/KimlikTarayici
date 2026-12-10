import BeamScanCore
import SwiftUI

/// The glass interface, built from the system's own parts: the window toolbar (the type switch, Share), a
/// clear glass pane, the step's buttons in the bottom bar, and a floating glass column for the scanner. It reads the
/// same `AppState` as the classic `ContentView`.
struct GlassRootView: View {
    @Environment(AppState.self) private var state
    @State private var panels = GlassPanels()
    @State private var paneMidX: CGFloat?
    /// The kind the pane shows: it follows `shownMode` once the old kind's words have faded out.
    @State private var displayedMode: ScanMode?
    @State private var isLeaving = false
    @State private var kindChange: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 480 pt: narrower, the toolbar pushed the type switch off the axis (470 pt) and then into its overflow menu
    /// (430 pt); it keeps the switch's size from its first layout, so the switch cannot narrow with the window instead.
    static let minimumSize = CGSize(width: 480, height: 460)

    /// Single and Batch are one flow here, shown under "ID Cards".
    private var shownMode: ScanMode { state.scanMode.usesCards ? .single : state.scanMode }

    var body: some View {
        GlassNavigation {
            // No transition between types: the frame is the same in all three, so only its words change. The ZStack
            // keeps one view for the toolbar to hang on: on the switching `workspace` the toolbar was rebuilt with each
            // type, and the type switch lost where its frame was.
            ZStack { workspace }
                .environment(\.kindIsLeaving, isLeaving)
                .onChange(of: shownMode) { _, mode in changeKind(to: mode) }
                #if os(iOS)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).midX } action: { paneMidX = $0 }
                #endif
                .modifier(GlassSwipeModes())
                .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: panels.showsScanner)
                .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: panels.showsIntelligence)
                .toolbar {
                    // The switch draws its own track: the toolbar's capsule sat 1.5 pt below it and cut the lens's top.
                    ToolbarItem(placement: .principal) { GlassTypeSwitch(paneMidX: paneMidX) }
                        .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .primaryAction) { GlassShareButton() }
                }
                .modifier(GlassWindowChrome())
                .navigationTitle("Beam Scan")
                .modifier(GlassMinimumSize(panelIsOpen: panels.isOpen))
        }
        .environment(panels)
        .modifier(GlassWindowBehavior())
    }

    /// A soft change of kind (owner): the old pane's content fades out, then the new kind replaces it without an
    /// animation and its words fade in (GlassHintPane). Animating the swap itself flashed the pane: the leaving and the
    /// arriving glass overlapped, and new glass materialised.
    private func changeKind(to mode: ScanMode) {
        kindChange?.cancel()
        guard !reduceMotion else { displayedMode = mode; return }
        withAnimation(.easeOut(duration: Self.fadeOut)) { isLeaving = true }
        kindChange = Task {
            try? await Task.sleep(for: .seconds(Self.fadeOut))
            guard !Task.isCancelled else { return }
            displayedMode = mode
            isLeaving = false
        }
    }

    private static let fadeOut = 0.15

    @ViewBuilder
    private var workspace: some View {
        switch displayedMode ?? shownMode {
        case .photos: GlassPhotosFlow()
        case .documents: GlassDocumentsFlow()
        case .single, .multi: GlassIDFlow()
        }
    }
}

/// The smallest Mac window, wider while a column is open. A phone's screen is its size: a minimum wider than the
/// screen pushed the pane past its margins, and an open sheet added the column's width and unwrapped the text.
private struct GlassMinimumSize: ViewModifier {
    let panelIsOpen: Bool

    func body(content: Content) -> some View {
        #if os(macOS)
        content.frame(
            minWidth: GlassRootView.minimumSize.width + (panelIsOpen ? GlassScannerPanel.width + GlassMetrics.margin : 0),
            minHeight: GlassRootView.minimumSize.height
        )
        #else
        content
        #endif
    }
}

/// Share, where a Mac puts it. Importing a file lives on the Scan button, and Settings in the app menu (⌘,). An iPhone
/// has no app menu, so there the same slot is one menu: Share, Clear All, Settings and Help, the last two as sheets
/// (rule 5).
private struct GlassShareButton: View {
    @Environment(AppState.self) private var state
    @State private var showsSettings = false
    @State private var showsHelp = false

    var body: some View {
        #if os(macOS)
        // The sharing menu points at this button; anchored on the window it opened over the type switch.
        share.help("Share…").background(SharingPresenter(urls: Bindable(state).shareURLs))
        #else
        Menu {
            share
            // Photos' Save button is a plain prominent button (a menu loses the tint), so Clear All lives here.
            Button(loc("Clear All…"), systemImage: "trash", role: .destructive) { state.confirmsClearAll = true }
                .disabled(!state.canClearAll)
            Button("Settings", systemImage: "gearshape") { showsSettings = true }
            Button("Beam Scan Help", systemImage: "questionmark.circle") { showsHelp = true }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        .sheet(isPresented: $showsHelp) {
            NavigationStack {
                HelpView()
                    .navigationTitle("Beam Scan Help")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { showsHelp = false } }
                    }
            }
        }
        #endif
    }

    private var share: some View {
        Button { Task { await state.prepareShare() } } label: {
            Label("Share…", systemImage: "square.and.arrow.up")
        }
        .disabled(!state.canShare)
    }
}

/// iOS shows the toolbar only inside a navigation stack; the Mac window has its own.
private struct GlassNavigation<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        content
        #else
        NavigationStack { content }
        #endif
    }
}

/// The toolbar of the Mac window: no title, no bar behind it. On iOS the bar is inline and transparent as well.
private struct GlassWindowChrome: ViewModifier {
    func body(content: Content) -> some View {
        #if os(macOS)
        content
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        #else
        content
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        #endif
    }
}

/// The scanner column and the Apple Intelligence column. On the Mac they float at the window's edges (the scanner's at
/// the left, Apple Intelligence's at the right, like the buttons that open them), on the same glass surface as the
/// pane: no panel of their own, no seam. They sit beside the pane, ending where it ends, so the bottom bar under both
/// keeps its place when one opens. On iPhone and iPad they are sheets.
struct GlassColumns: ViewModifier {
    @Environment(GlassPanels.self) private var panels

    func body(content: Content) -> some View {
        @Bindable var panels = panels
        #if os(macOS)
        content
            .safeAreaInset(edge: .leading, spacing: 0) {
                if panels.showsScanner {
                    GlassScannerPanel()
                        .frame(width: GlassScannerPanel.width)
                        // Its form scrolls on under the toolbar otherwise (see GlassScaffold).
                        .clipShape(.rect(cornerRadius: GlassMetrics.paneRadius))
                        .paneGlass()
                        .padding(.trailing, GlassMetrics.margin)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if panels.showsIntelligence {
                    GlassIntelligencePanel()
                        // The column's width, as the scanner's; on iPhone the sheet is the screen's width.
                        .frame(width: GlassScannerPanel.width)
                        .clipShape(.rect(cornerRadius: GlassMetrics.paneRadius))
                        .paneGlass()
                        .padding(.leading, GlassMetrics.margin)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
        #else
        content
            .sheet(isPresented: $panels.showsScanner) {
                GlassScannerPanel().presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $panels.showsIntelligence) {
                GlassIntelligencePanel().presentationDetents([.medium, .large])
            }
        #endif
    }
}

/// On a touch screen, a swipe sideways over the pane moves to the next or previous type, like the tabs above do.
private struct GlassSwipeModes: ViewModifier {
    @Environment(AppState.self) private var state
    @Environment(GlassPanels.self) private var panels

    func body(content: Content) -> some View {
        #if os(macOS)
        content
        #else
        content.simultaneousGesture(
            DragGesture(minimumDistance: 40).onEnded { drag in
                let across = drag.translation.width
                guard abs(across) > 80, abs(drag.translation.height) < abs(across) / 2, !state.scanner.isScanning,
                      !panels.showsCardFocus else { return }
                let modes = ScanMode.pickerModes
                let current = modes.firstIndex(of: state.scanMode.usesCards ? .single : state.scanMode) ?? 0
                let next = min(max(current + (across < 0 ? 1 : -1), 0), modes.count - 1)
                guard next != current else { return }
                withAnimation(.smooth) { state.scanMode = modes[next] == .single ? .multi : modes[next] }
            }
        )
        #endif
    }
}

extension EnvironmentValues {
    /// The kind is being switched away from: its pane's content fades out before the next kind replaces it (see
    /// `changeKind` and GlassScaffold).
    @Entry var kindIsLeaving = false
}
