import CoreGraphics
import Testing
@testable import BeamScanCore

// Behaviour: a fully transparent image does not count as a card reaching the border.
// Module: BeamScanCore (Deskew.touchesBorder). Existing tests: BeamScanCoreTests.swift (cards on glass).
// Instruction: "devam et" (all remaining items).

@Test func transparentImageDoesNotTouchTheBorder() throws {
    let size = 600
    let context = try #require(CGContext(
        data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    #expect(!Deskew.touchesBorder(image))
}
