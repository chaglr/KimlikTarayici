import KimlikCore
import SwiftUI

struct ScannerAdjustmentControls: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if let caps = state.connection.scannerCapabilities {
            if let support = caps.brightnessSupport {
                adjustment(loc("Brightness"), support: support, keyPath: \.brightness)
            }
            if let support = caps.contrastSupport {
                adjustment(loc("Contrast"), support: support, keyPath: \.contrast)
            }
            if caps.brightnessSupport != nil || caps.contrastSupport != nil {
                Button("Reset", action: state.settings.resetAdjustments)
            }
        }
    }

    private func adjustment(_ title: String, support: ScanAdjustmentSupport,
                            keyPath: ReferenceWritableKeyPath<OutputSettings, Int?>) -> some View {
        LabeledContent(title) {
            Slider(value: Binding(
                get: { Double(support.clamped(state.settings[keyPath: keyPath] ?? support.normal)) },
                set: { state.settings[keyPath: keyPath] = support.clamped(Int($0.rounded())) }
            ), in: Double(support.min)...Double(support.max), step: 1)
            .accessibilityLabel(title)
        }
    }
}
