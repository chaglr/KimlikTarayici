import CoreGraphics
import Testing
@testable import BeamScanCore

// Behaviour: working pixels of the silhouette map back to the whole source image (no rounding drift per axis).
// Module: BeamScanCore (Deskew.silhouette, InkRectangle). Existing tests: BeamScanCoreTests.swift (card detection).
// Instruction: "devam et" (all remaining items).

@Test func silhouetteMapsWorkingPixelsBackToTheWholeSource() throws {
    let (width, height) = (3000, 4200)
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)

    let shape = try #require(Deskew.silhouette(of: image))

    #expect(abs(Double(shape.width) * shape.inverseX - Double(width)) < 1e-6)
    #expect(abs(Double(shape.height) * shape.inverseY - Double(height)) < 1e-6)
}
