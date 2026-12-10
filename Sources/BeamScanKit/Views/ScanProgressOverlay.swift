import BeamScanCore
import SwiftUI

/// Progress over the tile being scanned. While the glass is read, the scan beam travels down the tile and the
/// part already passed is tinted; a glass panel in the middle shows the percentage, the phase, a progress bar
/// and Cancel. With Reduce Motion the beam is left out and only the progress bar moves.
struct ScanProgressOverlay: View {
    let phase: ScanPhase?
    let progress: Double
    /// The item being scanned, e.g. "Photo 2 of 3", shown above the phase.
    var detail: String?
    let onCancel: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var spokenStatus: String {
        ([detail, phase?.title ?? ScanPhase.scanning.title, percent] as [String?]).compactMap(\.self).joined(separator: ", ")
    }

    private var showsBeam: Bool { !reduceMotion && (phase == .preview || phase == .scanning) }
    /// "%45" in Turkish, "45 %" in German.
    private var percent: String { progress.formatted(.percent.precision(.fractionLength(0))) }

    var body: some View {
        ZStack {
            Rectangle().fill(Theme.surface.opacity(0.55))
            if showsBeam { beam }
            VStack(spacing: 6) {
                // One spoken status element; Cancel stays a separate, reachable button.
                VStack(spacing: 6) {
                    Text(percent)
                        .font(.title2.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                        .contentTransition(.numericText())
                        .animation(reduceMotion ? nil : .smooth(duration: 0.2), value: percent)
                    if let detail {
                        Text(verbatim: detail)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    Text(phase?.title ?? "")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    ProgressView(value: min(max(progress, 0), 1))
                        .progressViewStyle(.linear)
                        .tint(Theme.accent)
                        .frame(width: 140)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spokenStatus))
                .accessibilityAddTraits(.updatesFrequently)
                Button("Cancel", action: onCancel)
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .keyboardShortcut(.cancelAction)
                    .padding(.top, 4)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .themeGlass(in: .rect(cornerRadius: 16))
        }
        .accessibilityElement(children: .contain)
    }

    /// The lamp travels top to bottom; its position follows the estimated phase progress, so it never runs
    /// ahead of the scan.
    private var beam: some View {
        GeometryReader { geometry in
            let local = phase == .preview
                ? progress.normalized(in: ScanPhase.preview.slice)
                : progress.normalized(in: ScanPhase.scanning.slice)
            let y = geometry.size.height * local
            ZStack(alignment: .top) {
                Theme.accentFill.frame(height: y)
                ScanBeam().offset(y: y - 9)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .animation(.linear(duration: 0.1), value: y)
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
