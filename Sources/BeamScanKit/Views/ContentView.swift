#if os(macOS)
import AppKit
import BeamScanCore
import SwiftUI

/// Main window: card sidebar on the left, the window toolbar, the two sides of the selected card with a summary
/// underneath, and the A4 output panel on the right, on the system window background.
struct ContentView: View {
    @Environment(AppState.self) private var state
    @Environment(GuideState.self) private var guide
    @AppStorage("hasShownFirstRunGuide") private var hasShownGuide = false
    @Environment(\.undoManager) private var undoManager
    @State private var isDropTargeted = false
    @State private var showsInspector = true
    /// The card list on the left; remembered between launches, and hidden for more room.
    /// Kept in `@State` and written to the defaults by hand: as `@AppStorage` every change posted a defaults
    /// notification, and the toolbar flashed each time the list was shown or hidden.
    @State private var showsCardList = UserDefaults.standard.object(forKey: "showsCardList") as? Bool ?? true
    @State private var zoomRouter = ZoomRouter()
    /// Drives the window's opening motion: the content settles in from slightly small and transparent.
    @State private var hasAppeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let minimumWidth: CGFloat = 760

    var body: some View {
        HStack(spacing: 0) {
            cardListPanel
            modeWorkspace
                .id(state.scanMode)
                .transition(.blurReplace)
                .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            a4Panel
        }
        // One motion for the whole switch: the workspace blurs across while the side panels open or close.
        .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: state.scanMode)
        .scaleEffect(hasAppeared || reduceMotion ? 1 : 0.97)
        .opacity(hasAppeared || reduceMotion ? 1 : 0)
        .animation(reduceMotion ? nil : .smooth(duration: 0.5), value: hasAppeared)
        .onAppear { hasAppeared = true }
        // After the animations above: the toolbar must not animate when a panel opens or closes.
        .toolbar { MainToolbar(showsInspector: $showsInspector, showsCardList: $showsCardList) }
        .toolbar(removing: .title)
        // No separator line under the toolbar: the glass panels and the glass items define the edge.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .tint(Theme.accent)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Beam Scan")
        .frame(minWidth: Self.minimumWidth, minHeight: 560)
        .environment(\.zoomRouter, zoomRouter)
        .focusedSceneValue(\.appState, state)
        .focusedSceneValue(\.inspectorVisible, $showsInspector)
        .focusedSceneValue(\.zoomRouter, zoomRouter)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            cancelScanBeforeQuit()
            PrivateTemp.removeAll()
            UserDefaults.standard.set(showsCardList, forKey: "showsCardList")
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            // Saved here, not when toggled: a defaults write while the toolbar is on screen made it flash.
            UserDefaults.standard.set(showsCardList, forKey: "showsCardList")
            state.connection.printer.isInactive = true
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            state.connection.printer.isInactive = false
        }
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
        .sheet(isPresented: Binding(
            get: { state.deck.cardAwaitingTemplate != nil },
            set: { if !$0 { state.deck.cardAwaitingTemplate = nil } }
        )) {
            if let cardID = state.deck.cardAwaitingTemplate {
                TemplatePickerSheet(cardID: cardID)
            }
        }
        .sheet(
            isPresented: Bindable(state.batch).session.showsChoice,
            onDismiss: { Task { await state.batch.sheetDismissed() } },
            content: { BatchSaveSheet() }
        )
        .disabled(state.isImporting)
        .filePanels()
        .dropDestination(for: URL.self) { urls, _ in
            let accepted = urls.filter(InputFileTypes.accepts)
            guard !accepted.isEmpty, !state.scanner.isScanning, !state.isImporting else { return false }
            state.startImport(accepted)
            return true
        } isTargeted: { isDropTargeted = $0 }
        .overlay {
            if isDropTargeted {
                RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.accent, lineWidth: 3)
                    .allowsHitTesting(false)
            }
        }
        .focusedSceneValue(\.deleteSelection, SelectionDeletion(
            enabled: state.canDeleteSelection,
            action: { state.deleteSelection(undoManager: undoManager) }
        ))
        .background(SharingPresenter(urls: Bindable(state).shareURLs))
        .modifier(ClearAllConfirmation())
    }

    private var modeWorkspace: some View {
        VStack(spacing: 0) {
            switch state.scanMode {
            case .documents: DocumentsWorkspace()
            case .multi: BatchWorkspace()
            case .photos: PhotosWorkspace()
            case .single: singleWorkspace
            }
        }
    }

    // The panels read their flag in their own body. Read here, a toggle re-ran `ContentView.body`, rebuilt
    // the toolbar, and every toolbar item faded and came back.
    private var cardListPanel: some View {
        CardListPanel(isShown: $showsCardList, isAvailable: state.scanMode.usesCards)
    }

    private var a4Panel: some View {
        A4Panel(isShown: $showsInspector, isAvailable: state.scanMode.usesCards)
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

    /// Single mode: the two sides of the selected card and the stats row.
    @ViewBuilder
    private var singleWorkspace: some View {
        ScanWorkspace()
        SummaryRow(deck: state.deck, settings: state.settings)
    }
}

/// Compact page summary under the workspace: "1 card · 0/2 sides scanned · 600 dpi" with a small progress bar.
private struct SummaryRow: View {
    let deck: CardDeck
    let settings: OutputSettings

    private var neededSides: Int { deck.cards.map(\.sides.count).reduce(0, +) }
    private var text: String {
        [
            loc("\(deck.cards.count) cards"),
            "\(deck.pageImages.count)/\(neededSides) " + loc("sides scanned"),
            "\(settings.dpi) dpi"
        ].joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 10) {
            ProgressView(value: Double(deck.pageImages.count), total: Double(max(neededSides, 1)))
                .progressViewStyle(.linear)
                .tint(Theme.accent)
                .frame(width: 56)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.callout)
                .monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .contentTransition(.numericText())
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .animation(.default, value: deck.pageImages.count)
    }
}

private enum SidePanel {
    static let cornerRadius: CGFloat = 22
    /// Gap between a panel and the window edge, the toolbar and the workspace.
    static let inset: CGFloat = 8
}

/// The card list. It stays in the tree and only its width animates: inserting and removing it rebuilt the
/// toolbar, so every toolbar item blinked when the list was shown or hidden.
private struct CardListPanel: View {
    @Binding var isShown: Bool
    /// Only the card modes have a list; in the others it stays closed whatever the toggle says.
    let isAvailable: Bool

    var body: some View {
        // A floating glass panel instead of a hairline: no line meets the toolbar.
        CardRail()
            .clipShape(.rect(cornerRadius: SidePanel.cornerRadius))
            .themeGlass(in: .rect(cornerRadius: SidePanel.cornerRadius))
            .padding(SidePanel.inset)
            .collapsible(isShown: isShown && isAvailable, width: 190 + 2 * SidePanel.inset, alignment: .trailing)
    }
}

/// The A4 panel. It stays in the tree and only its width animates: inserting and removing it rebuilt the
/// toolbar (every item blinked), and the system `.inspector` broke the safe area under the toolbar.
private struct A4Panel: View {
    @Binding var isShown: Bool
    let isAvailable: Bool

    var body: some View {
        OutputInspector()
            .frame(width: 280)
            .clipShape(.rect(cornerRadius: SidePanel.cornerRadius))
            .themeGlass(in: .rect(cornerRadius: SidePanel.cornerRadius))
            .padding(SidePanel.inset)
            .collapsible(isShown: isShown && isAvailable, width: 280 + 2 * SidePanel.inset, alignment: .leading)
    }
}

/// Animates a panel to zero width. Hit testing and accessibility switch off only after the close animation:
/// switched in its first frame, they made the toolbar flash when a panel closed.
private struct Collapsible: ViewModifier {
    let isShown: Bool
    let width: CGFloat
    let alignment: Alignment
    @State private var isLive: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(isShown: Bool, width: CGFloat, alignment: Alignment) {
        self.isShown = isShown
        self.width = width
        self.alignment = alignment
        _isLive = State(initialValue: isShown)
    }

    func body(content: Content) -> some View {
        content
            .frame(width: isShown ? width : 0, alignment: alignment)
            .clipped()
            .allowsHitTesting(isLive)
            .accessibilityHidden(!isLive)
            .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: isShown)
            .task(id: isShown) {
                if isShown {
                    isLive = true
                } else {
                    try? await Task.sleep(for: .milliseconds(350))
                    if !Task.isCancelled { isLive = false }
                }
            }
    }
}

private extension View {
    func collapsible(isShown: Bool, width: CGFloat, alignment: Alignment) -> some View {
        modifier(Collapsible(isShown: isShown, width: width, alignment: alignment))
    }
}
#endif
