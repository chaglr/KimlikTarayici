import CoreGraphics
import Testing
@testable import KimlikTarayici
import KimlikCore

// Behaviour: once a recognition finishes, the cache no longer holds the scanned image.
// Module: KimlikTarayici, ImageProcessor. Existing tests: none for the cache.
// Instruction: "devam et".

@Test func recognitionCacheLetsGoOfTheImageWhenDone() async throws {
    let processor = ImageProcessor()
    let context = try #require(CGContext(
        data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue
    ))
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
    let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)

    _ = await processor.recognize(image, policy: RecognitionPolicy(useAppleIntelligence: false))

    #expect(processor.cachedRecognitionCount == 0)
}
