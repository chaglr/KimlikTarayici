import SwiftUI

/// The type of the page, as the system's own tab bar: `Picker` with the macOS 27 `.tabs` style, the glass bar whose
/// lens follows the pointer when it is dragged left or right. Nothing of it is drawn here, so it behaves, animates and
/// adapts to appearance and accessibility settings the way the system's do.
struct GlassTypeSwitch: View {
    @Environment(AppState.self) private var state

    /// The tab the lens is on: moves with the click, ahead of the page, which follows from the state.
    @State private var shown = ScanMode.single

    private let modes = ScanMode.pickerModes
    /// ID Cards is the batch flow, so Single and Batch both count as it.
    private var selected: ScanMode { state.scanMode.usesCards ? .single : state.scanMode }

    var body: some View {
        Picker("Type", selection: $shown) {
            ForEach(modes) { mode in
                Label(mode.title, systemImage: mode.symbol)
                    .accessibilityLabel(mode.title).help(mode.title).foregroundStyle(.secondary).tag(mode)
            }
        }
        .pickerStyle(.tabs)
        .foregroundStyle(.secondary)
        .labelsHidden()
        .fixedSize()
        .disabled(state.scanner.isScanning)
        .onAppear { shown = selected }
        .onChange(of: shown) { select(shown) }
        .onChange(of: selected) { shown = selected }
    }

    private func select(_ mode: ScanMode) {
        // ID Cards is the batch flow: one card or many, fronts then backs.
        if mode != selected { state.scanMode = mode == .single ? .multi : mode }
    }
}
