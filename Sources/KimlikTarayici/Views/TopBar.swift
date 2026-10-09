import KimlikCore
import SwiftUI

/// Mint's minimal top bar: the scanner status on the left, the one lime scan action in the middle,
/// the panel toggle on the right.
struct TopBar: View {
    @Environment(AppState.self) private var state
    @Binding var showsInspector: Bool

    var body: some View {
        HStack(spacing: 10) {
            ScannerStatusControl(connection: state.connection)
            ThemeSegmented(selection: Bindable(state).scanMode, options: ScanMode.allCases) { $0.title }
                .frame(width: 130)
                .disabled(state.scanner.isScanning)
                .help("Single: scans cards one at a time. Batch: scans all cards on the glass together.")
            Spacer(minLength: 12)
            mainAction
                .buttonStyle(.pillProminent)
                .layoutPriority(1)
            Spacer(minLength: 12)
            Button("Preview", systemImage: "sidebar.right") {
                withAnimation(.easeInOut(duration: 0.25)) { showsInspector.toggle() }
            }
            .buttonStyle(.themeIcon(active: showsInspector))
            .help("Show/hide the A4 preview panel (⌥⌘I)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// ⌘T (Scan menu): the next missing side in Single mode, the current batch step in Batch mode.
    @ViewBuilder
    private var mainAction: some View {
        if state.scanMode == .multi {
            Button {
                Task { await state.batch.runStep() }
            } label: {
                Label(state.batch.stepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "square.stack.3d.down.right")
                    .lineLimit(1)
            }
            .disabled(!state.batch.canRunStep)
            .help("⌘T – next step of the batch scan")
        } else {
            Button {
                Task { await state.scanNext() }
            } label: {
                Label(state.deck.nextStepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "scanner")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .disabled(!state.scanner.canStart)
            .help("⌘T – scans the next missing side")
        }
    }
}
