import BeamScanCore
import SwiftUI

/// The crop editor on a side shown alone, on the Mac and the iPhone: the uncropped scan fitted to the card's place, with
/// four corners to drag onto the document's own corners. Done cuts along them, taking out tilt and perspective, so an
/// automatic crop that took too much or too little is put right from the whole scan.
struct SideCornerEditor: View {
    /// The uncropped scan.
    let image: ScanImage
    /// Where the corners start (pixels, top-left origin: top-left, top-right, bottom-right, bottom-left); nil starts
    /// them just inside the scan's edges.
    let start: [CGPoint]?
    let onApply: ([CGPoint]) -> Void
    let onCancel: () -> Void
    /// The corners in image pixels, as `start`.
    @State private var corners: [CGPoint] = []

    var body: some View {
        GeometryReader { proxy in
            let fit = ZoomState.fitRect(content: image.pixelSize, in: proxy.size)
            let shown = corners.map { point(onScreen: $0, fit: fit) }
            ZStack(alignment: .topLeading) {
                Image(decorative: image.cgImage, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                if shown.count == 4 {
                    outline(shown, in: proxy.size)
                    ForEach(shown.indices, id: \.self) { index in
                        handle(index, at: shown[index], fit: fit)
                    }
                }
            }
            .clipShape(.rect(cornerRadius: GlassMetrics.cardRadius(width: proxy.size.width)))
            // Under the card, so the buttons never hide a corner.
            .overlay(alignment: .bottom) {
                buttons.frame(height: 0, alignment: .top)
            }
        }
        .onAppear(perform: reset)
        // A new scan (an undo, a redaction burned in) puts the corners back where that one starts.
        .onChange(of: ObjectIdentifier(image.cgImage)) { reset() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(loc("Crop"))
    }

    private func reset() {
        let size = image.pixelSize
        let inset = min(size.width, size.height) * Self.startInset
        corners = start?.count == 4 ? start ?? [] : [
            CGPoint(x: inset, y: inset), CGPoint(x: size.width - inset, y: inset),
            CGPoint(x: size.width - inset, y: size.height - inset), CGPoint(x: inset, y: size.height - inset)
        ]
    }

    /// Share of the scan's shorter side the corners start inside its edges when no outline was found.
    private static let startInset = 0.05

    private func point(onScreen pixel: CGPoint, fit: CGRect) -> CGPoint {
        CGPoint(x: fit.minX + pixel.x / image.pixelSize.width * fit.width, y: fit.minY + pixel.y / image.pixelSize.height * fit.height)
    }

    /// A point on screen as image pixels, kept on the scan.
    private func pixel(fromScreen point: CGPoint, fit: CGRect) -> CGPoint {
        let size = image.pixelSize
        return CGPoint(
            x: min(max((point.x - fit.minX) / fit.width * size.width, 0), size.width),
            y: min(max((point.y - fit.minY) / fit.height * size.height, 0), size.height)
        )
    }

    /// What falls outside the corners is dimmed; the corners are joined by a line in the accent colour.
    private func outline(_ shown: [CGPoint], in size: CGSize) -> some View {
        let quad = Path { path in path.addLines(shown); path.closeSubpath() }
        return ZStack {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addPath(quad)
            }
            .fill(.black.opacity(0.5), style: FillStyle(eoFill: true))
            quad.stroke(.tint, lineWidth: 2)
        }
        .allowsHitTesting(false)
    }

    private func handle(_ index: Int, at center: CGPoint, fit: CGRect) -> some View {
        Circle()
            .fill(.background)
            .strokeBorder(.tint, lineWidth: 3)
            .frame(width: Self.handleSize, height: Self.handleSize)
            // A larger target than the dot, so a finger finds it.
            .frame(width: Self.handleTarget, height: Self.handleTarget)
            .contentShape(.circle)
            .position(center)
            .gesture(DragGesture(minimumDistance: 0, coordinateSpace: .local).onChanged { value in
                corners[index] = pixel(fromScreen: value.location, fit: fit)
            })
            .accessibilityElement()
            .accessibilityLabel(Self.cornerNames[index])
            .accessibilityValue(place(of: corners[index]))
            .help(Self.cornerNames[index])
            // VoiceOver and Switch Control cannot drag: each corner moves in steps of 1 % of the scan.
            .accessibilityActions {
                ForEach(Self.steps, id: \.0) { name, step in
                    Button(name) { move(index, by: step) }
                }
            }
    }

    /// Where a corner is, as shares of the scan's width and height.
    private func place(of corner: CGPoint) -> String {
        let size = image.pixelSize
        let across = Double(corner.x / max(size.width, 1)).formatted(.percent.precision(.fractionLength(0)))
        let down = Double(corner.y / max(size.height, 1)).formatted(.percent.precision(.fractionLength(0)))
        return loc("\(across) across, \(down) down")
    }

    private static let handleSize: CGFloat = 18
    private static let handleTarget: CGFloat = 44
    private static let cornerNames = [
        loc("Top-left corner"), loc("Top-right corner"), loc("Bottom-right corner"), loc("Bottom-left corner")
    ]
    private static let steps: [(String, CGVector)] = [
        (loc("Move Left"), CGVector(dx: -1, dy: 0)), (loc("Move Right"), CGVector(dx: 1, dy: 0)),
        (loc("Move Up"), CGVector(dx: 0, dy: -1)), (loc("Move Down"), CGVector(dx: 0, dy: 1))
    ]

    private func move(_ index: Int, by step: CGVector) {
        let size = image.pixelSize, distance = max(size.width, size.height) / 100
        corners[index] = CGPoint(
            x: min(max(corners[index].x + step.dx * distance, 0), size.width),
            y: min(max(corners[index].y + step.dy * distance, 0), size.height)
        )
    }

    /// Corners dragged onto one another enclose no document: a slip, as the rectangle editors ignore small boxes.
    private var enclosesADocument: Bool {
        guard corners.count == 4 else { return false }
        let area = corners.indices.reduce(0.0) { sum, index in
            let (first, second) = (corners[index], corners[(index + 1) % 4])
            return sum + first.x * second.y - second.x * first.y
        }
        return abs(area) / 2 > Self.minimumArea
    }

    /// Square pixels below which the corners are taken for a slip.
    private static let minimumArea = 100.0 * 100.0

    private var buttons: some View {
        GlassEffectContainer(spacing: GlassMetrics.unit) { HStack(spacing: GlassMetrics.unit) {
            Button(loc("Cancel"), action: onCancel)
                .buttonStyle(.glass)
                .accessibilityLabel(loc("Cancel Crop"))
                .accessibilityInputLabels([loc("Cancel"), loc("Cancel Crop")])
            Button(loc("Done")) { onApply(corners) }
                .glassStyle(prominent: true)
                .disabled(!enclosesADocument)
                .accessibilityLabel(loc("Apply Crop"))
                .accessibilityInputLabels([loc("Done"), loc("Apply Crop")])
                .keyboardShortcut(.defaultAction)
        } }
        // See GlassCardFocus: buttons that come and go inside a glass container do so without an animation.
        .transaction { $0.animation = nil }
        .padding(GlassMetrics.unit)
    }
}

/// `SideCornerEditor` in a sheet, for a document page or a photo (Crop… in their tile menus). It shows the scan the page
/// or photo was cut from, with the corners it was cut along, or a little inside the edges when it was never cut.
struct CornerCropSheet: View {
    let image: ScanImage
    let corners: [CGPoint]?
    let onApply: ([CGPoint]) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SideCornerEditor(image: image, start: corners) { corners in
            dismiss()
            onApply(corners)
        } onCancel: {
            dismiss()
        }
        .padding(GlassMetrics.margin)
        // The buttons hang under the scan.
        .padding(.bottom, GlassMetrics.controlHeight + GlassMetrics.unit * 2)
        #if os(macOS)
        .frame(width: 560, height: 560)
        #endif
    }
}
