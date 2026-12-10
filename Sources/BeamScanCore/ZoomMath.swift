import CoreGraphics
import Foundation

/// Pure zoom/pan model for a content (image or page) shown "fitted" in a view.
///
/// Scale 1 is the fitted layout (content centred, aspect preserved); the offset moves the zoomed
/// content relative to that centred layout. All view coordinates have a top-left origin.
public struct ZoomState: Sendable, Equatable {
    public static let minScale: CGFloat = 1
    public static let maxScale: CGFloat = 8
    /// Scale used by double-click: 600 dpi scans at pixel size would exceed `maxScale`, so 3x it is.
    public static let doubleClickScale: CGFloat = 3

    public var scale: CGFloat
    public var offset: CGSize

    public init(scale: CGFloat = 1, offset: CGSize = .zero) {
        self.scale = scale
        self.offset = offset
    }

    /// Scales up to this still count as unzoomed, absorbing floating-point rounding around 1.
    static let unzoomedTolerance: CGFloat = 1.001

    public var isZoomed: Bool { scale > Self.unzoomedTolerance }

    /// The content rectangle at scale 1.
    public static func fitRect(content: CGSize, in view: CGSize) -> CGRect {
        guard content.width > 0, content.height > 0, view.width > 0, view.height > 0 else { return .zero }
        let factor = min(view.width / content.width, view.height / content.height)
        let size = CGSize(width: content.width * factor, height: content.height * factor)
        return CGRect(x: (view.width - size.width) / 2, y: (view.height - size.height) / 2,
                      width: size.width, height: size.height)
    }

    /// Where the whole content currently lies in view coordinates.
    public func zoomedRect(content: CGSize, in view: CGSize) -> CGRect {
        let fit = Self.fitRect(content: content, in: view)
        let midX = view.width / 2, midY = view.height / 2
        return CGRect(
            x: midX + offset.width + (fit.minX - midX) * scale, y: midY + offset.height + (fit.minY - midY) * scale,
            width: fit.width * scale, height: fit.height * scale
        )
    }

    /// Scale limited to the allowed range and offset limited so the content always covers the view
    /// (or stays centred on an axis where it is smaller than the view).
    public func clamped(content: CGSize, in view: CGSize) -> ZoomState {
        let fit = Self.fitRect(content: content, in: view)
        guard !fit.isEmpty else { return ZoomState() }
        let newScale = min(max(scale, Self.minScale), Self.maxScale)
        func axis(offset: CGFloat, fitMin: CGFloat, fitMax: CGFloat, viewLength: CGFloat) -> CGFloat {
            let centre = viewLength / 2
            let low = viewLength - (centre + (fitMax - centre) * newScale)
            let high = -(centre + (fitMin - centre) * newScale)
            guard low <= high else { return 0 }
            return min(max(offset, low), high)
        }
        return ZoomState(scale: newScale, offset: CGSize(
            width: axis(offset: offset.width, fitMin: fit.minX, fitMax: fit.maxX, viewLength: view.width),
            height: axis(offset: offset.height, fitMin: fit.minY, fitMax: fit.maxY, viewLength: view.height)
        ))
    }

    /// Zooms to `newScale` keeping the content under `point` (view coordinates) fixed.
    public func zoomed(to newScale: CGFloat, around point: CGPoint, content: CGSize, in view: CGSize) -> ZoomState {
        let target = min(max(newScale, Self.minScale), Self.maxScale)
        let ratio = target / scale
        let midX = view.width / 2, midY = view.height / 2
        let moved = ZoomState(scale: target, offset: CGSize(
            width: point.x - midX - (point.x - midX - offset.width) * ratio,
            height: point.y - midY - (point.y - midY - offset.height) * ratio
        ))
        return moved.clamped(content: content, in: view)
    }

    public func panned(by translation: CGSize, content: CGSize, in view: CGSize) -> ZoomState {
        ZoomState(scale: scale, offset: CGSize(
            width: offset.width + translation.width, height: offset.height + translation.height
        )).clamped(content: content, in: view)
    }

    /// View point to content coordinates (unclamped; may lie outside the content).
    public func contentPoint(fromView point: CGPoint, content: CGSize, in view: CGSize) -> CGPoint {
        let rect = zoomedRect(content: content, in: view)
        guard rect.width > 0, rect.height > 0 else { return .zero }
        return CGPoint(x: (point.x - rect.minX) / rect.width * content.width,
                       y: (point.y - rect.minY) / rect.height * content.height)
    }

    public func viewPoint(fromContent point: CGPoint, content: CGSize, in view: CGSize) -> CGPoint {
        let rect = zoomedRect(content: content, in: view)
        guard content.width > 0, content.height > 0 else { return .zero }
        return CGPoint(x: rect.minX + point.x / content.width * rect.width,
                       y: rect.minY + point.y / content.height * rect.height)
    }

    /// A rectangle drawn in the view as a rectangle in content coordinates, clipped to the content.
    public func contentRect(fromView rect: CGRect, content: CGSize, in view: CGSize) -> CGRect {
        let origin = contentPoint(fromView: rect.origin, content: content, in: view)
        let end = contentPoint(fromView: CGPoint(x: rect.maxX, y: rect.maxY), content: content, in: view)
        return CGRect(x: origin.x, y: origin.y, width: end.x - origin.x, height: end.y - origin.y)
            .intersection(CGRect(origin: .zero, size: content))
    }
}
