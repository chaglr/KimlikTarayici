#if !os(macOS)
import KimlikCore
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
            .contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 4).onChanged { value in
                let (start, end) = (value.startLocation, value.location)
                selection = CGRect(
                    x: min(start.x, end.x), y: min(start.y, end.y),
                    width: abs(end.x - start.x), height: abs(end.y - start.y)
                ).intersection(fit)
            })
            .overlay(alignment: .bottom) {
                if let selection { buttons(ZoomState().contentRect(fromView: selection, content: image.pixelSize, in: proxy.size)) }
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

    private func buttons(_ pixelRect: CGRect) -> some View {
        HStack(spacing: GlassMetrics.unit) {
            Button(loc("Cancel")) { selection = nil }
                .buttonStyle(.glass)
                .accessibilityLabel(isRedacting ? loc("Cancel Redaction") : loc("Cancel Crop"))
            Button(loc("Done")) {
                selection = nil
                onApply(pixelRect)
            }
            .buttonStyle(.glassProminent)
            // The Mac ignores rectangles this small too: they are a slip, not a selection.
            .disabled(pixelRect.width <= 10 || pixelRect.height <= 10)
            .accessibilityLabel(isRedacting ? loc("Apply Redaction") : loc("Apply Crop"))
        }
        .padding(GlassMetrics.unit)
    }
}
#endif
