import CoreGraphics
@testable import BeamScanCore
import Testing

private let content = CGSize(width: 1000, height: 600)
private let view = CGSize(width: 500, height: 400)

private func close(_ lhs: CGFloat, _ rhs: CGFloat, _ tolerance: CGFloat = 1e-6) -> Bool { abs(lhs - rhs) <= tolerance }

@Suite struct ZoomTests {
    @Test func fitRectCentresContent() {
        let fit = ZoomState.fitRect(content: content, in: view)
        #expect(close(fit.width, 500) && close(fit.height, 300))
        #expect(close(fit.minY, 50) && close(fit.minX, 0))
    }

    @Test func scaleIsClamped() {
        let state = ZoomState()
        let center = CGPoint(x: 250, y: 200)
        #expect(state.zoomed(to: 100, around: center, content: content, in: view).scale == ZoomState.maxScale)
        #expect(state.zoomed(to: 0.1, around: center, content: content, in: view).scale == ZoomState.minScale)
        #expect(ZoomState(scale: 20).clamped(content: content, in: view).scale == ZoomState.maxScale)
    }

    @Test func zoomKeepsPointFixed() {
        let point = CGPoint(x: 120, y: 140)
        let before = ZoomState()
        let contentUnder = before.contentPoint(fromView: point, content: content, in: view)
        let after = before.zoomed(to: 3, around: point, content: content, in: view)
        let back = after.viewPoint(fromContent: contentUnder, content: content, in: view)
        #expect(close(back.x, point.x, 1e-6) && close(back.y, point.y, 1e-6))
        // And again from an already panned state.
        let more = after.zoomed(to: 5, around: CGPoint(x: 300, y: 220), content: content, in: view)
        let under = after.contentPoint(fromView: CGPoint(x: 300, y: 220), content: content, in: view)
        let again = more.viewPoint(fromContent: under, content: content, in: view)
        #expect(close(again.x, 300, 1e-6) && close(again.y, 220, 1e-6))
    }

    @Test func zoomOutReturnsToFit() {
        let zoomed = ZoomState().zoomed(to: 4, around: CGPoint(x: 10, y: 10), content: content, in: view)
        let fit = zoomed.zoomed(to: 1, around: CGPoint(x: 10, y: 10), content: content, in: view)
        #expect(fit == ZoomState())
    }

    @Test func panIsClampedToBounds() {
        let state = ZoomState().zoomed(to: 2, around: CGPoint(x: 250, y: 200), content: content, in: view)
        let panned = state.panned(by: CGSize(width: 10_000, height: 10_000), content: content, in: view)
        let rect = panned.zoomedRect(content: content, in: view)
        #expect(close(rect.minX, 0))
        #expect(rect.minY <= 0 + 1e-9 || close(rect.minY, 0) || rect.height <= view.height)
        let other = state.panned(by: CGSize(width: -10_000, height: -10_000), content: content, in: view)
        #expect(close(other.zoomedRect(content: content, in: view).maxX, view.width))
    }

    @Test func smallContentStaysCentred() {
        // At 1x the content is 300 high in a 400 high view: vertical pan must be impossible.
        let panned = ZoomState().panned(by: CGSize(width: 50, height: 50), content: content, in: view)
        #expect(panned.offset == .zero)
    }

    @Test func coordinateRoundTrip() {
        let state = ZoomState().zoomed(to: 2.5, around: CGPoint(x: 400, y: 100), content: content, in: view)
        let point = CGPoint(x: 333, y: 222)
        let inContent = state.contentPoint(fromView: point, content: content, in: view)
        let back = state.viewPoint(fromContent: inContent, content: content, in: view)
        #expect(close(back.x, point.x) && close(back.y, point.y))
    }

    @Test func cropRectAtFit() {
        let state = ZoomState()
        // Fit rect is (0,50,500,300) for 1000x600 pixels: factor 2.
        let rect = state.contentRect(fromView: CGRect(x: 100, y: 100, width: 100, height: 50), content: content, in: view)
        #expect(close(rect.minX, 200) && close(rect.minY, 100) && close(rect.width, 200) && close(rect.height, 100))
    }

    @Test func cropRectUnderZoomAndPan() {
        let state = ZoomState().zoomed(to: 4, around: CGPoint(x: 250, y: 200), content: content, in: view)
        let viewRect = CGRect(x: 100, y: 120, width: 200, height: 80)
        let rect = state.contentRect(fromView: viewRect, content: content, in: view)
        // Mapping the pixel rectangle back must reproduce the drawn rectangle.
        let origin = state.viewPoint(fromContent: rect.origin, content: content, in: view)
        let end = state.viewPoint(fromContent: CGPoint(x: rect.maxX, y: rect.maxY), content: content, in: view)
        #expect(close(origin.x, viewRect.minX) && close(origin.y, viewRect.minY))
        #expect(close(end.x, viewRect.maxX) && close(end.y, viewRect.maxY))
        // Fit shows 2 pixels per point; at 4x one point is 0.5 pixel.
        #expect(close(rect.width, 100) && close(rect.height, 40))
    }

    @Test func cropRectOnPillarboxedPortraitImage() {
        // The iPhone editor: a portrait 600x1000 image fitted into 500x400 sits at x 130...370, 0.4 points per pixel.
        let portrait = CGSize(width: 600, height: 1000)
        let rect = ZoomState().contentRect(
            fromView: CGRect(x: 150, y: 40, width: 80, height: 120), content: portrait, in: view
        )
        #expect(close(rect.minX, 50) && close(rect.minY, 100) && close(rect.width, 200) && close(rect.height, 300))
    }

    @Test func cropRectIsClippedToImage() {
        let rect = ZoomState().contentRect(
            fromView: CGRect(x: -50, y: 0, width: 700, height: 500), content: content, in: view
        )
        #expect(rect == CGRect(origin: .zero, size: content))
    }
}
