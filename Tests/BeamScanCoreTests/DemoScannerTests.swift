import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

// Behaviour: the demo scanner answers the real eSCL client like a scanner with six sample cards on the glass,
// turning them over on each whole-glass scan, so App Review can run the whole two-sided flow without hardware.
// Module: BeamScanCore, DemoScanner and DemoScannerProtocol through ESCLClient. Existing tests: none.
// Instruction: plan and build a demo mode for App Review.

@Suite("Demo scanner", .serialized)
struct DemoScannerTests {
    private let client = ESCLClient(baseURL: DemoScanner.baseURL, scannerID: DemoScanner.scannerID)

    @Test func answersCapabilitiesAndStatus() async throws {
        let caps = try await client.capabilities()
        #expect(caps.platenResolutions == DemoScanner.resolutions)
        #expect(try await client.status() == .idle)
    }

    @Test func previewShowsAllCardsAndTheSidesAlternate() async throws {
        DemoScanner.showsBacks.withLock { $0 = false }
        let caps = try await client.capabilities()
        let fronts = try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        let preview = try ImageLoader.load(fronts, dpi: 75)
        let rects = MultiCard.detectCards(in: preview)
        #expect(rects.count == DemoScanner.names.count)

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

    /// The same two-sided flow against demo profiles that behave like other brands' scanners: PNG or PDF only,
    /// Letter glass, no scan regions, previews snapped to another resolution, a grey lid, 200 for a new job. Detection,
    /// cutting and the glass warnings run with the generic scanner profile, as for any scanner that is not the HP.
    @Test(arguments: DemoScanner.Profile.allCases)
    func twoSidedFlowWorksWithEveryProfile(_ profile: DemoScanner.Profile) async throws {
        DemoScanner.profile.withLock { $0 = profile }
        defer { DemoScanner.profile.withLock { $0 = .standard } }
        DemoScanner.showsBacks.withLock { $0 = false }
        ESCLClient.regionlessScanners.withLock { $0.removeAll() }
        let caps = try await client.capabilities()
        let scanner = ScannerProfile.automatic(makeAndModel: caps.makeAndModel)
        #expect(scanner == .default)

        let preview = try ImageLoader.load(
            try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true), dpi: 75
        )
        let rects = MultiCard.detectCards(in: preview, profile: scanner)
        #expect(rects.count == DemoScanner.names.count, "\(profile): cards found on the preview")
        let analysis = AutoCrop.analyse(preview, profile: scanner)
        #expect(analysis.cardRects == rects, "\(profile): analysis finds the same cards")
        // Six cards are several objects; a closed lid, grey or white, is never taken for an open one.
        #expect(!analysis.warnings.contains(.lidOpen), "\(profile): lid")
        #expect(analysis.warnings == AutoCrop.glassWarnings(in: preview, profile: scanner), "\(profile): warnings")
        let region = try #require(MultiCard.scanRegion(for: rects, previewDPI: 75))
        let frontsData = try await client.scanPlaten(dpi: 300, color: .color, capabilities: caps, region: region)
        let fronts = try ImageLoader.load(frontsData, dpi: 300)
        #expect(abs(fronts.pixelSize.width - region.width) < 6, "\(profile): region width")
        #expect(abs(fronts.pixelSize.height - region.height) < 6, "\(profile): region height")
        let crops = MultiCard.crops(of: rects, previewDPI: 75, from: fronts, region: region, profile: scanner)
        #expect(crops.count == DemoScanner.names.count, "\(profile): crops")
        for (index, crop) in crops.enumerated() {
            let card = Deskew.extractCard(from: crop, fixUpsideDown: false, completesCutEdges: true, profile: scanner)
            #expect(card.foundEdges, "\(profile), card \(index + 1): edges")
            let size = try #require(card.cardSize, "\(profile), card \(index + 1): size")
            #expect(abs(size.width - CardGeometry.id1LongSide) < 1, "\(profile), card \(index + 1): width \(size.width)")
            #expect(abs(size.height - CardGeometry.id1ShortSide) < 1, "\(profile), card \(index + 1): height \(size.height)")
        }
        // Turning the cards over still works: the next preview shows the backs.
        let backs = try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true)
        let backsPreview = try ImageLoader.load(backs, dpi: 75)
        #expect(
            MultiCard.detectCards(in: backsPreview, profile: scanner).count == DemoScanner.names.count,
            "\(profile): cards found on the backs"
        )
    }

    /// Every sample card lies straight on the glass, front and back, so none may come out turned or warn as hard to
    /// read. Runs the app's path: preview, region scan, crops, then cutting each card.
    @Test(arguments: [300, 600])
    func everySampleCardStaysTheWayItLies(dpi: Int) async throws {
        DemoScanner.showsBacks.withLock { $0 = false }
        let caps = try await client.capabilities()
        for side in ["fronts", "backs"] {
            let preview = try ImageLoader.load(
                try await client.scanPlaten(dpi: 75, color: .color, capabilities: caps, isPreview: true), dpi: 75
            )
            let rects = MultiCard.detectCards(in: preview)
            let region = try #require(MultiCard.scanRegion(for: rects, previewDPI: 75))
            let scan = try ImageLoader.load(
                try await client.scanPlaten(dpi: dpi, color: .color, capabilities: caps, region: region), dpi: Double(dpi)
            )
            for (index, crop) in MultiCard.crops(of: rects, previewDPI: 75, from: scan, region: region).enumerated() {
                let card = Deskew.extractCard(from: crop)
                #expect(card.quarterTurns == 0, "\(side), card \(index + 1), \(dpi) dpi")
                // A clean sample card is readable: the advisory blur and glare check stays quiet.
                #expect(Readability.issues(of: card.image).isEmpty, "\(side), card \(index + 1), \(dpi) dpi")
            }
        }
    }
}
