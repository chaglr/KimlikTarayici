import KimlikCore
import SwiftUI

/// Shows an image fitted to the available space with zoom/pan (see `ZoomableCanvas`).
/// Dragging a rectangle crops to it; while zoomed in, hold ⌥ to draw the rectangle.
/// The callback receives the selection in image pixel coordinates (top-left origin).
struct CropImageView: View {
    let image: ScanImage
    let onCrop: (CGRect) -> Void

    var body: some View {
        ZoomableCanvas(
            contentSize: image.pixelSize,
            resetToken: AnyHashable(ObjectIdentifier(image.cgImage)),
            onSelect: onCrop
        ) { _ in
            Image(decorative: image.cgImage, scale: 1)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
        }
    }
}
