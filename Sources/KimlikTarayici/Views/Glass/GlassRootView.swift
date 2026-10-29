import KimlikCore
import SwiftUI

/// The glass interface, built from the system's own parts: the window toolbar (the tabs picker for the type, Share), a
/// clear glass pane, the step's buttons in the bottom bar, and a floating glass column for the scanner. It reads the
/// same `AppState` as the classic `ContentView`.
struct GlassRootView: View {
    @Environment(AppState.self) private var state
    @State private var panels = GlassPanels()

    static let minimumSize = CGSize(width: 420, height: 460)

    /// Single and Batch are one flow here, shown under "ID Cards".
    private var shownMode: ScanMode { state.scanMode.usesCards ? .single : state.scanMode }

    var body: some View {
        GlassNavigation {
            // No transition between types: the frame is the same in all three, so only its words change.
            workspace
                .modifier(GlassSwipeModes())
                .modifier(GlassColumns())
                // The soft grey of the system's secondary label for every text, instead of the near-white of the primary.
                .foregroundStyle(.secondary)
                .animation(.smooth(duration: 0.4), value: panels.showsScanner)
                .animation(.smooth(duration: 0.4), value: panels.showsIntelligence)
                .toolbar {
                    ToolbarItem(placement: .principal) { GlassTypeSwitch() }
                    ToolbarItem(placement: .primaryAction) { GlassShareButton() }
                }
                .modifier(GlassWindowChrome())
                .navigationTitle("Beam Scan")
                .modifier(GlassMinimumSize(panelIsOpen: panels.isOpen))
        }
        .environment(panels)
        .modifier(GlassWindowBehavior())
    }

    @ViewBuilder
    private var workspace: some View {
        switch shownMode {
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
/// has no app menu, so there the same slot is one menu: Share, Settings and Help, the last two as sheets (rule 5).
private struct GlassShareButton: View {
    @Environment(AppState.self) private var state
    @State private var showsSettings = false
    @State private var showsHelp = false

    var body: some View {
        #if os(macOS)
        share.help("Share…")
        #else
        Menu {
            share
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
/// pane: no panel of their own, no seam. On iPhone and iPad they are sheets.
private struct GlassColumns: ViewModifier {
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
                        .glassEffect(.clear, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(.leading, GlassMetrics.margin)
                        .padding(.bottom, GlassMetrics.margin)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if panels.showsIntelligence {
                    GlassIntelligencePanel()
                        // The column's width, as the scanner's; on iPhone the sheet is the screen's width.
                        .frame(width: GlassScannerPanel.width)
                        .clipShape(.rect(cornerRadius: GlassMetrics.paneRadius))
                        .glassEffect(.clear, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(.trailing, GlassMetrics.margin)
                        .padding(.bottom, GlassMetrics.margin)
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
