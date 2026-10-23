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
        // No transition between types: the frame is the same in all three, so only its words change.
        workspace
            // Each column opens on the side of its button: the scanner's at the left edge, Apple Intelligence's at the right.
            // They float like the pane, on the same window surface: no panel of their own, no seam.
            .safeAreaInset(edge: .leading, spacing: 0) {
                if panels.showsScanner {
                    GlassScannerPanel()
                        .frame(width: GlassScannerPanel.width)
                        .glassEffect(.clear, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(.leading, GlassMetrics.margin)
                        .padding(.bottom, GlassMetrics.margin)
                        .transition(.move(edge: .leading).combined(with: .opacity))
                }
            }
            .safeAreaInset(edge: .trailing, spacing: 0) {
                if panels.showsIntelligence {
                    GlassIntelligencePanel()
                        .glassEffect(.clear, in: .rect(cornerRadius: GlassMetrics.paneRadius))
                        .padding(.trailing, GlassMetrics.margin)
                        .padding(.bottom, GlassMetrics.margin)
                        .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            // The soft grey of the system's secondary label for every text, instead of the near-white of the primary.
            .foregroundStyle(.secondary)
            .animation(.smooth(duration: 0.4), value: panels.showsScanner)
            .animation(.smooth(duration: 0.4), value: panels.showsIntelligence)
            .toolbar {
                ToolbarItem(placement: .principal) { GlassTypeSwitch() }
                ToolbarItem(placement: .primaryAction) { GlassShareButton() }
            }
            .toolbar(removing: .title)
            .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
            .navigationTitle("Beam Scan")
            .frame(
                minWidth: Self.minimumSize.width + (panels.isOpen ? GlassScannerPanel.width + GlassMetrics.margin : 0),
                minHeight: Self.minimumSize.height
            )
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

/// Share, where a Mac puts it. Importing a file lives on the Scan button, and Settings in the app menu (⌘,).
private struct GlassShareButton: View {
    @Environment(AppState.self) private var state

    var body: some View {
        Button { Task { await state.prepareShare() } } label: {
            Label("Share…", systemImage: "square.and.arrow.up")
        }
        .disabled(!state.canShare)
        .help("Share…")
    }
}
