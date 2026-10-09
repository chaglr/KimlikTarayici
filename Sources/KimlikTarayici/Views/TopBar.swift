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
                .help("Tekli: kartları tek tek tarar. Çoklu: camdaki tüm kartları birlikte tarar.")
            Spacer(minLength: 12)
            mainAction
                .buttonStyle(.pillProminent)
                .layoutPriority(1)
            Spacer(minLength: 12)
            Button("Önizleme", systemImage: "sidebar.right") {
                withAnimation(.easeInOut(duration: 0.25)) { showsInspector.toggle() }
            }
            .buttonStyle(.themeIcon(active: showsInspector))
            .help("A4 önizleme panelini göster/gizle (⌥⌘I)")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    /// ⌘T (Tarama menu): the next missing side in Tekli mode, the current batch step in Çoklu mode.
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
            .help("⌘T – çoklu taramanın sıradaki adımı")
        } else {
            Button {
                Task { await state.scanNext() }
            } label: {
                Label(state.deck.nextStepTitle, systemImage: state.scanner.isScanning ? "hourglass" : "scanner")
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .disabled(!state.scanner.canStart)
            .help("⌘T – sıradaki eksik yüzü tarar")
        }
    }
}
