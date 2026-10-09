import KimlikCore
import SwiftUI

/// Mint-style progress over the tile being scanned: a filling lime ring with the percentage, and while the
/// glass is being read a faint lime light sweeping across the tile, tinting what is already "scanned".
struct ScanProgressOverlay: View {
    let phase: ScanPhase?
    let progress: Double
    let onCancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var sweeps: Bool { phase == .preview || phase == .scanning }
    /// "%45" in Turkish, "45 %" in German.
    private var percent: String { progress.formatted(.percent.precision(.fractionLength(0))) }

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.55))
            if sweeps { scanLight }
            VStack(spacing: 10) {
                ZStack {
                    ParticleRing(progress: progress)
                    VStack(spacing: 2) {
                        Text(percent)
                            .font(Theme.display(44))
                            .monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                            .contentTransition(.numericText())
                        Text(phase?.title ?? "")
                            .themeLabel()
                    }
                }
                .frame(maxWidth: 260, maxHeight: 180)
                Button("Cancel", action: onCancel)
                    .buttonStyle(.pill)
                    .controlSize(.small)
                    .keyboardShortcut(.cancelAction)
            }
            .padding(12)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(phase?.title ?? ScanPhase.scanning.title), \(percent)"))
    }

    private var scanLight: some View {
        return GeometryReader { geometry in
            // The bar position follows the estimated phase progress, so it never runs ahead of the scan.
            let local = phase == .preview
                ? progress.normalized(in: ScanPhase.preview.slice)
                : progress.normalized(in: ScanPhase.scanning.slice)
            let x = geometry.size.width * local
            ZStack(alignment: .leading) {
                Theme.accent.opacity(0.07).frame(width: x)
                LinearGradient(colors: [.clear, Theme.accent.opacity(0.45)], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 36)
                    .offset(x: x - 36)
                Rectangle().fill(Theme.accent).frame(width: 1.5).offset(x: x - 1).shadow(color: Theme.accent, radius: 6)
            }
            .animation(reduceMotion ? nil : .linear(duration: 0.1), value: x)
        }
        .clipped()
        .allowsHitTesting(false)
    }
}

private extension Double {
    func normalized(in range: ClosedRange<Double>) -> Double {
        min(max((self - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }
}
