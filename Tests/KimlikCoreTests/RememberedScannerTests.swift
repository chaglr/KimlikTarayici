import Foundation
import Testing
@testable import KimlikCore

struct RememberedScannerTests {
    private let uuid = "550e8400-e29b-41d4-a716-446655440000"
    private let url = URL(string: "http://scanner.test:8080/eSCL")!

    private func caps(uuid: String? = nil, model: String? = nil) -> ScannerCapabilities {
        ScannerCapabilities(
            version: "2.0", platenResolutions: [300], maxWidth: 2480, maxHeight: 3508,
            uuid: uuid, makeAndModel: model
        )
    }

    @Test func parsesIdentityFromCapabilities() {
        let capabilities = ScannerCapabilities(xml: """
        <scan:ScannerCapabilities xmlns:scan="urn:scan" xmlns:pwg="urn:pwg">
          <pwg:UUID>urn:uuid:550e8400-e29b-41d4-a716-446655440000</pwg:UUID>
          <pwg:MakeAndModel>HP &amp; Scanner</pwg:MakeAndModel>
        </scan:ScannerCapabilities>
        """)
        #expect(capabilities.uuid == "urn:uuid:\(uuid)")
        #expect(capabilities.makeAndModel == "HP & Scanner")
        #expect(ScannerCapabilities.fallback.uuid == nil)
    }

    @Test func roundTripsNewFormat() throws {
        let scanner = RememberedScanner(id: "Office\tScanner", url: url, capabilities: caps(uuid: uuid, model: "HP Scanner"))
        let stored = try #require(scanner.stored)
        let parsed = try #require(RememberedScanner(stored: stored))
        #expect(parsed == scanner)
        #expect(parsed.matches(caps(uuid: " URN:UUID:\(uuid.uppercased()) ", model: " hp  scanner\n")))
    }

    @Test func rejectsMismatchesAndMissingIdentity() {
        let scanner = RememberedScanner(id: uuid, url: url, capabilities: caps(uuid: uuid, model: "HP Scanner"))
        #expect(!scanner.matches(caps(uuid: "550e8400-e29b-41d4-a716-446655440001", model: "HP Scanner")))
        #expect(!scanner.matches(caps(uuid: uuid, model: "Other Scanner")))
        #expect(scanner.matches(caps(model: "HP Scanner")))  // no UUID reported: the model alone decides
        #expect(!scanner.matches(.fallback))
        let modelOnly = RememberedScanner(id: "Office", url: url, capabilities: caps(model: "HP Scanner"))
        #expect(modelOnly.matches(caps(model: "HP Scanner")))
        #expect(!modelOnly.matches(caps(model: "Other Scanner")))
    }

    @Test func readsOldFormatWithoutTrustingUnknownIdentity() throws {
        let old = try #require(RememberedScanner(stored: "\(uuid)\t\(url.absoluteString)"))
        #expect(old.url == url)
        #expect(old.matches(caps(uuid: uuid)))
        #expect(!old.matches(caps(uuid: "550e8400-e29b-41d4-a716-446655440001")))
        let named = try #require(RememberedScanner(stored: "Office Scanner\t\(url.absoluteString)"))
        #expect(!named.matches(caps(model: "Office Scanner")))
    }

    @Test(arguments: ["", "id", "\thttp://scanner.test", "id\t", "id\tfile:///tmp/scanner", "id\thttp://x\textra"])
    func rejectsMalformedFormat(_ stored: String) {
        #expect(RememberedScanner(stored: stored) == nil)
    }
}
