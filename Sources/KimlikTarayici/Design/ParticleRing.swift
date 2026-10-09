import SwiftUI

/// Mint's glowing ring of lime particles on a tilted ellipse. `progress` (0…1) lights the ring up
/// clockwise from the top, so it doubles as a scan progress indicator; nil shows the full idle ring.
struct ParticleRing: View {
    var progress: Double?
    var particleCount = 420
    var color = Theme.accent
    /// Keeps the shimmer running while `progress` is nil. Off by default: an idle ring is a static frame,
    /// so it costs no CPU/GPU. Reduce Motion always wins.
    var animatesWhenIdle = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isStatic: Bool { reduceMotion || (progress == nil && !animatesWhenIdle) }

    var body: some View {
        TimelineView(.animation(paused: isStatic)) { timeline in
            Canvas { context, size in
                let time = isStatic ? 0 : timeline.date.timeIntervalSinceReferenceDate
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radiusX = size.width * 0.46, radiusY = size.height * 0.40
                let tilt = -0.18
                context.addFilter(.blur(radius: 0.4))
                for index in 0..<particleCount {
                    // Deterministic pseudo-random values per particle, so the ring does not flicker.
                    let seed = Double(index) * 12.9898
                    let random = { (offset: Double) in (sin(seed + offset) * 43758.5453).truncatingRemainder(dividingBy: 1).magnitude }
                    let fraction = Double(index) / Double(particleCount)
                    let lit = progress.map { fraction <= $0 } ?? true
                    let angle = fraction * 2 * .pi - .pi / 2 + sin(time * 0.3 + seed) * 0.01
                    let spread = (random(1) - 0.5) * 10 + sin(time * 0.8 + seed) * 1.5
                    let x = cos(angle) * (radiusX + spread), y = sin(angle) * (radiusY + spread)
                    let point = CGPoint(
                        x: center.x + x * cos(tilt) - y * sin(tilt),
                        y: center.y + x * sin(tilt) + y * cos(tilt)
                    )
                    // Brighter, larger particles towards the bottom-left, as in Mint.
                    let weight = 0.35 + 0.65 * (0.5 + 0.5 * sin(angle + 2.2))
                    let size = (0.8 + random(2) * 2.2) * weight
                    let alpha = (lit ? 0.35 + 0.65 * weight : 0.07) * (0.6 + 0.4 * sin(time * 1.7 + seed).magnitude)
                    context.fill(
                        Path(ellipseIn: CGRect(x: point.x - size / 2, y: point.y - size / 2, width: size, height: size)),
                        with: .color(color.opacity(alpha))
                    )
                }
            }
        }
        .drawingGroup()
        .accessibilityHidden(true)
    }
}

/// Faint scattered stars on the black canvas. Drawn once as a static Canvas (no timeline), so it never
/// animates or redraws unless its size changes.
struct StarfieldBackground: View {
    var body: some View {
        Canvas { context, size in
            for index in 0..<180 {
                let seed = Double(index) * 78.233
                let random = { (offset: Double) in (sin(seed + offset) * 43758.5453).truncatingRemainder(dividingBy: 1).magnitude }
                let point = CGPoint(x: random(1) * size.width, y: random(2) * size.height)
                let radius = 0.4 + random(3) * 0.9
                context.fill(
                    Path(ellipseIn: CGRect(x: point.x, y: point.y, width: radius * 2, height: radius * 2)),
                    with: .color(.white.opacity(0.08 + random(4) * 0.22))
                )
            }
        }
        .background(Theme.background)
        .ignoresSafeArea()
    }
}
