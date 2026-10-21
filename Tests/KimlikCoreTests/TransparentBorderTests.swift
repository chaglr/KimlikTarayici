import CoreGraphics
import Testing
@testable import KimlikCore

// Behaviour: a fully transparent image does not count as a card reaching the border.
// Module: KimlikCore (Deskew.touchesBorder). Existing tests: KimlikCoreTests.swift (cards on glass).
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
