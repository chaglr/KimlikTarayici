#if !os(macOS)
import BeamScanCore
import SwiftUI

/// The iPhone's crop and redact editor on a side shown alone (the Mac uses `CropImageView`): drag a rectangle over
/// the fitted image, then Done hands it over in image pixels. Cropping dims what falls outside the rectangle;
/// redacting previews the black box.
struct SideRectEditor: View {
    let image: ScanImage
    let isRedacting: Bool
    let onApply: (CGRect) -> Void
    /// The drawn rectangle in view points, kept inside the fitted image.
    @State private var selection: CGRect?

    var body: some View {
        GeometryReader { proxy in
            let fit = ZoomState.fitRect(content: image.pixelSize, in: proxy.size)
            ZStack(alignment: .topLeading) {
                Image(decorative: image.cgImage, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                if let selection { preview(selection, in: proxy.size) }
            }
            // The image is clipped here, not by the card focus, so the buttons can stand below it.
            .clipShape(.rect(cornerRadius: GlassMetrics.cardRadius(width: proxy.size.width)))
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 4).onChanged { value in
                let (start, end) = (value.startLocation, value.location)
                let drawn = CGRect(
                    x: min(start.x, end.x), y: min(start.y, end.y),
                    width: abs(end.x - start.x), height: abs(end.y - start.y)
                ).intersection(fit)
                // A drag wholly outside the image (e.g. in a pillarbox) gives a null rect, which is no selection.
                selection = drawn.isEmpty ? nil : drawn
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(loc("Scanned image"))
            .accessibilityAddTraits(.isImage)
            // VoiceOver and Switch Control cannot drag: the Mac's keyboard crop steps start and shape the rectangle.
            .accessibilityActions {
                ForEach(Self.adjustments, id: \.0) { name, adjustment in
                    Button(name) { adjust(adjustment, fit: fit) }
                }
            }
            // Under the card, so the buttons never hide what was drawn.
            .overlay(alignment: .bottom) {
                Group {
                    if let selection {
                        buttons(ZoomState().contentRect(fromView: selection, content: image.pixelSize, in: proxy.size))
                    } else {
                        Text(GlassCardFocus.editorHint(redacting: isRedacting))
                            .font(.callout)
                            .multilineTextAlignment(.center)
                            .padding(GlassMetrics.unit)
                    }
                }
                // A zero-high frame on the bottom edge: the buttons or the hint hang down from it.
                .frame(height: 0, alignment: .top)
            }
        }
        // A new image (a redaction burned in, an undo) makes the old rectangle meaningless.
        .onChange(of: ObjectIdentifier(image.cgImage)) { selection = nil }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isRedacting ? loc("Redact") : loc("Crop"))
    }

    @ViewBuilder private func preview(_ rect: CGRect, in size: CGSize) -> some View {
        if isRedacting {
            Rectangle().fill(.black)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
        } else {
            Path { path in
                path.addRect(CGRect(origin: .zero, size: size))
                path.addRect(rect)
            }
            .fill(.black.opacity(0.5), style: FillStyle(eoFill: true))
            Rectangle().strokeBorder(.tint, lineWidth: 2)
                .frame(width: rect.width, height: rect.height)
                .offset(x: rect.minX, y: rect.minY)
        }
    }

    private static let adjustments: [(String, CropAdjustment)] = [
        (loc("Move Left"), .moveLeft), (loc("Move Right"), .moveRight), (loc("Move Up"), .moveUp),
        (loc("Move Down"), .moveDown), (loc("Make Wider"), .wider), (loc("Make Narrower"), .narrower),
        (loc("Make Taller"), .taller), (loc("Make Shorter"), .shorter)
    ]

    /// One keyboard crop step on the selection, which starts as the Mac's centered default when there is none.
    private func adjust(_ adjustment: CropAdjustment, fit: CGRect) {
        let unit = selection.map {
            CGRect(x: ($0.minX - fit.minX) / fit.width, y: ($0.minY - fit.minY) / fit.height,
                   width: $0.width / fit.width, height: $0.height / fit.height)
        }
        let next = (unit.map { KeyboardCrop(rect: $0) } ?? KeyboardCrop()).adjusted(adjustment, fine: false).rect
        selection = CGRect(x: fit.minX + next.minX * fit.width, y: fit.minY + next.minY * fit.height,
                           width: next.width * fit.width, height: next.height * fit.height)
    }

    private func buttons(_ pixelRect: CGRect) -> some View {
        GlassEffectContainer(spacing: GlassMetrics.unit) { HStack(spacing: GlassMetrics.unit) {
            Button(loc("Cancel")) { selection = nil }
                .buttonStyle(.glass)
                .accessibilityLabel(isRedacting ? loc("Cancel Redaction") : loc("Cancel Crop"))
            Button(loc("Done")) {
                selection = nil
                onApply(pixelRect)
            }
            .glassStyle(prominent: true)
            // The Mac ignores rectangles this small too: they are a slip, not a selection.
            .disabled(pixelRect.width <= 10 || pixelRect.height <= 10)
            .accessibilityLabel(isRedacting ? loc("Apply Redaction") : loc("Apply Crop"))
        } }
        // See GlassCardFocus: buttons that come and go inside a glass container do so without an animation.
        .transaction { $0.animation = nil }
        .padding(GlassMetrics.unit)
    }
}
#endif
