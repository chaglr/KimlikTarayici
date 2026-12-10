import CoreGraphics
import Testing
@testable import BeamScanCore

// Behaviour: a pale card (no dark print, just a lighter tone) on white glass is still cut out.
// Module: BeamScanCore (Deskew.extractCard). Existing tests: BeamScanCoreTests.swift (dark card on glass).
// Instruction: "devam et".

@Test func paleCardIsFoundWithoutDarkPrint() throws {
    let width = 1200, height = 760
    let context = try #require(CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    context.setFillColor(gray: 0.9, alpha: 1)   // pale card: above the 215 ink threshold, below the 244 silhouette one
    context.fill(CGRect(x: 200, y: 150, width: 800, height: 500))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
    #expect(Deskew.extractCard(from: image).foundEdges)
}
