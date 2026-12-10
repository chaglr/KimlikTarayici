import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

// Behaviour: previews cover the scanner's whole glass whatever its size, and a scanner that takes no scan region
// (MaxScanRegions 0, or a region refused with 400 / 409 while idle) gets whole-glass scans with the region cut
// out here, remembered for the rest of the session.
// Module: BeamScanCore, ESCLClient.scanArea / jobXML / scanPlaten, ScannerCapabilities.maxScanRegions.
// Existing tests: ESCLRobustnessTests (always sends a region). Instruction: make the app work with any AirScan scanner.

@Suite("Glass size and scan regions", .serialized)
struct RegionFallbackTests {
    private let letter = ScannerCapabilities(version: "2.0", platenResolutions: [75, 300], maxWidth: 2550, maxHeight: 3300)

    @Test func previewCoversTheWholeGlassOtherScansStayWithinA4() {
        #expect(ESCLClient.scanArea(region: nil, capabilities: letter, wholeGlass: true) == CGRect(x: 0, y: 0, width: 2550, height: 3300))
        #expect(ESCLClient.scanArea(region: nil, capabilities: letter) == CGRect(x: 0, y: 0, width: 2480, height: 3300))
        // A card in the strip right of the A4 width is kept, not cut off.
        let card = CGRect(x: 1500, y: 100, width: 1011, height: 637)
        #expect(ESCLClient.scanArea(region: card, capabilities: letter) == card.intersection(CGRect(x: 0, y: 0, width: 2550, height: 3300)))
        #expect(ESCLClient.jobXML(dpi: 75, color: .color, capabilities: letter, isPreview: true).contains("<pwg:Width>2550</pwg:Width>"))
    }

    @Test func regionCanBeLeftOut() {
        let xml = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: letter, region: CGRect(x: 0, y: 0, width: 600, height: 600),
                                    includeRegion: false)
        #expect(!xml.contains("ScanRegion"))
        #expect(xml.contains("<scan:XResolution>300</scan:XResolution>"))
    }

    @Test func readsMaxScanRegions() {
        let xml = """
        <scan:ScannerCapabilities xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03">
          <scan:Platen><scan:PlatenInputCaps><scan:MaxScanRegions>0</scan:MaxScanRegions></scan:PlatenInputCaps></scan:Platen>
        </scan:ScannerCapabilities>
        """
        #expect(ScannerCapabilities(xml: xml).maxScanRegions == 0)
    }

    @Test func refusedRegionFallsBackToTheWholeGlassAndCrops() async throws {
        let host = "regionless.test"
        // The whole A4 area at 75 dpi, as a scanner sends it when it scans its glass.
        let context = try #require(ScanImage.makeContext(width: 620, height: 877))
        context.setFillColor(gray: 0.9, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 620, height: 877))
        let pale = try #require(context.makeImage())
        let glass = try #require(ScanImage(cgImage: pale, dpi: 75).jpegData())
        let posts = Script([.http(400, [:], Data()), .http(201, ["Location": "/eSCL/ScanJobs/1"], Data())])
        StubProtocol.install(host: host) { request in
            request.httpMethod == "POST" ? posts.next() : .http(200, ["Content-Type": "image/jpeg"], glass)
        }
        let client = ESCLClient(baseURL: URL(string: "http://\(host)/eSCL")!, requestTimeout: 5, session: StubProtocol.session(),
                                scannerID: host, sleep: SleepLog().sleeper)
        let region = CGRect(x: 400, y: 400, width: 1200, height: 600)
        let data = try await client.scanPlaten(dpi: 75, color: .color, capabilities: .fallback, region: region)
        let first = try ImageLoader.load(data, dpi: 75)
        #expect(first.pixelSize == CGSize(width: 300, height: 150))
        #expect(StubProtocol.requests(host: host).filter { $0.httpMethod == "POST" }.count == 2)

        // Remembered: the next scan goes straight to the whole glass, with one request.
        _ = try await client.scanPlaten(dpi: 75, color: .color, capabilities: .fallback, region: region)
        #expect(StubProtocol.requests(host: host).filter { $0.httpMethod == "POST" }.count == 3)
    }
}
