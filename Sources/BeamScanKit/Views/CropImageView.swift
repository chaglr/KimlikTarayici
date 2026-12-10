#if os(macOS)
import Foundation
import BeamScanCore
import SwiftUI

/// Shows an image fitted to the available space with zoom/pan (see `ZoomableCanvas`).
/// Dragging a rectangle crops to it; while zoomed in, hold ⌥ to draw the rectangle.
/// Keyboard: arrows move, ⇧ + arrows resize, Return applies, Escape cancels.
/// The callback receives the selection in image pixel coordinates (top-left origin).
struct CropImageView: View {
    /// What a drawn rectangle does; only changes what VoiceOver says.
    enum Purpose { case crop, redact }

    let image: ScanImage
    var purpose = Purpose.crop
    /// Changes reset the zoom; nil resets it whenever the image changes.
    var resetToken: AnyHashable?
    let onCrop: (CGRect) -> Void

    var body: some View {
        ZoomableCanvas(
            contentSize: image.pixelSize,
            resetToken: resetToken ?? AnyHashable(ObjectIdentifier(image.cgImage)),
            onSelect: onCrop,
            describeSelection: describe,
            applyActionName: purpose == .crop ? loc("Apply Crop") : loc("Apply Redaction"),
            cancelActionName: purpose == .crop ? loc("Cancel Crop") : loc("Cancel Redaction")
        ) { _ in
            Image(decorative: image.cgImage, scale: 1)
                .resizable()
                .interpolation(.high)
                .antialiased(true)
        }
    }

    /// Spoken crop rectangle in millimetres (from the scan's dpi).
    private func describe(_ rect: CGRect) -> String {
        let millimetres = { (pixels: CGFloat) in
            Measurement(value: Double(pixels) / image.dpi * 25.4, unit: UnitLength.millimeters)
                .formatted(.measurement(width: .abbreviated, usage: .asProvided,
                                        numberFormatStyle: .number.precision(.fractionLength(0))))
        }
        let (left, top) = (millimetres(rect.minX), millimetres(rect.minY))
        let (width, height) = (millimetres(rect.width), millimetres(rect.height))
        return switch purpose {
        case .crop: loc("Crop area: \(left) from left, \(top) from top, \(width) wide, \(height) tall")
        case .redact: loc("Redact area: \(left) from left, \(top) from top, \(width) wide, \(height) tall")
        }
    }
}
#endif
