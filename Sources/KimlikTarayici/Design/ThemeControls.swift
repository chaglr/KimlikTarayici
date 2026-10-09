import SwiftUI

/// The signature motif: a thin horizontal light beam, like a flatbed scanner's lamp (as in the app icon).
/// `intensity` 1 is the lit lamp with its glow; a small value draws the dim, static idle line.
struct ScanBeam: View {
    var intensity = 1.0

    var body: some View {
        ZStack {
            // Soft glow above and below the line; purely decorative and static.
            LinearGradient(
                colors: [.clear, Theme.beam.opacity(0.28 * intensity), .clear],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 18)
            Rectangle()
                .fill(Theme.beam.opacity(intensity))
                .frame(height: 1.5)
        }
        .frame(height: 18)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Empty-state illustration: a card outline (portrait, text lines) crossed by a dim, static beam.
/// Never animates.
struct CardOutlineIllustration: View {
    var body: some View {
        GeometryReader { geometry in
            let width = min(geometry.size.width, geometry.size.height * 1.58)
            let height = width / 1.58
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: width * 0.06)
                    .strokeBorder(Theme.textTertiary.opacity(0.45), lineWidth: 1.2)
                Circle()
                    .strokeBorder(Theme.textTertiary.opacity(0.35), lineWidth: 1)
                    .frame(width: height * 0.36, height: height * 0.36)
                    .offset(x: width * 0.1, y: height * 0.22)
                VStack(alignment: .leading, spacing: height * 0.08) {
                    ForEach([0.42, 0.32, 0.36], id: \.self) { fraction in
                        Capsule()
                            .fill(Theme.textTertiary.opacity(0.25))
                            .frame(width: width * fraction, height: max(2, height * 0.05))
                    }
                }
                .offset(x: width * 0.42, y: height * 0.26)
                ScanBeam(intensity: 0.35)
                    .frame(width: width * 1.08)
                    .offset(x: -width * 0.04, y: height * 0.62 - 9)
            }
            .frame(width: width, height: height)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1.58, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
