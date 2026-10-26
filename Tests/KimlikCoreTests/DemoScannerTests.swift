import CoreGraphics
import Foundation
@testable import KimlikCore
import Testing

// Behaviour: the demo scanner answers the real eSCL client like a scanner with two sample cards on the glass,
// turning them over on each whole-glass scan, so App Review can run the whole two-sided flow without hardware.
// Module: KimlikCore, DemoScanner and DemoScannerProtocol through ESCLClient. Existing tests: none.
// Instruction: plan and build a demo mode for App Review.

@Suite("Demo scanner", .serialized)
struct DemoScannerTests {
    private let client = ESCLClient(baseURL: DemoScanner.baseURL, scannerID: DemoScanner.scannerID)

    @Test func answersCapabilitiesAndStatus() async throws {
        let caps = try await client.capabilities()
        #expect(caps.platenResolutions == DemoScanner.resolutions)
        #expect(try await client.status() == .idle)
    }

    @Test func previewShowsTwoCardsAndTheSidesAlternate() async throws {
        DemoScanner.showsBacks.withLock { $0 = false }
        let caps = try await client.capabilities()
        let fronts = try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        let preview = try ImageLoader.load(fronts, dpi: 75)
        let rects = MultiCard.detectCards(in: preview)
        #expect(rects.count == 2)

        // The cards' region at 300 dpi comes back cropped to that region, still showing the fronts.
        let region = try #require(MultiCard.scanRegion(for: rects, previewDPI: 75))
        let scan = try await client.scanPlaten(dpi: 300, color: .color, capabilities: caps, region: region)
        let cropped = try ImageLoader.load(scan, dpi: 300)
        #expect(abs(cropped.pixelSize.width - region.width) < 4)
        #expect(abs(cropped.pixelSize.height - region.height) < 4)

        let backs = try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        let frontsAgain = try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        #expect(backs != fronts)
        #expect(frontsAgain == fronts)
    }
}
