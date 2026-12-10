import CoreGraphics
import Foundation
@testable import BeamScanCore
import Testing

// Behaviour: scanners that are not the HP OfficeJet 5200 work: a typed address tries the usual eSCL ports, Bonjour
// rename numbers do not break name matching, Letter and duplex-only feeders are accepted, and a sheet-fed scanner
// without glass is accepted for documents and refused clearly for glass scans.
// Module: BeamScanCore, ScannerService, Documents, ScannerCapabilities, ESCLClient. Existing tests cover only the HP
// behaviour. Instruction: make the app work with any AirScan scanner.

@Suite("Other scanners")
struct ScannerVarietyTests {
    @Test func bareAddressTriesTheUsualPorts() {
        #expect(ScannerService.manualCandidates("192.168.1.20").map(\.absoluteString) == [
            "http://192.168.1.20/eSCL", "https://192.168.1.20/eSCL", "http://192.168.1.20:8080/eSCL"
        ])
        #expect(ScannerService.manualCandidates("192.168.1.20:631").map(\.absoluteString) == ["http://192.168.1.20:631/eSCL"])
        #expect(ScannerService.manualCandidates("https://scanner.local").map(\.absoluteString) == ["https://scanner.local/eSCL"])
        #expect(ScannerService.manualCandidates("  ").isEmpty)
    }

    @Test func bonjourRenameNumberIsNotPartOfTheName() {
        #expect(ScannerService.baseName("Canon MF650C (2)") == "Canon MF650C")
        #expect(ScannerService.baseName("HP OfficeJet Pro 8020 [1A2B3C]") == "HP OfficeJet Pro 8020")
        #expect(ScannerService.baseName("EPSON ET-2850 Series") == "EPSON ET-2850 Series")
    }

    private func capabilities(_ body: String) -> String {
        """
        <scan:ScannerCapabilities xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03" \
        xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">\(body)</scan:ScannerCapabilities>
        """
    }

    private let feeder = """
        <scan:SettingProfiles><scan:SettingProfile>
          <scan:ColorModes><scan:ColorMode>RGB24</scan:ColorMode></scan:ColorModes>
          <scan:SupportedResolutions><scan:DiscreteResolutions><scan:DiscreteResolution>
            <scan:XResolution>300</scan:XResolution><scan:YResolution>300</scan:YResolution>
          </scan:DiscreteResolution></scan:DiscreteResolutions></scan:SupportedResolutions>
        </scan:SettingProfile></scan:SettingProfiles>
        """

    @Test func letterAndDuplexOnlyFeedersAreAccepted() throws {
        let letter = ScannerCapabilities(xml: capabilities("""
            <scan:Platen><scan:PlatenInputCaps><scan:MaxWidth>2550</scan:MaxWidth></scan:PlatenInputCaps></scan:Platen>
            <scan:Adf><scan:AdfDuplexInputCaps><scan:MaxWidth>2550</scan:MaxWidth><scan:MaxHeight>3300</scan:MaxHeight>\(feeder)
            </scan:AdfDuplexInputCaps></scan:Adf>
            """))
        #expect(letter.hasFeeder)
        try Documents.validateFeeder(letter)
        // The feeder job asks for the feeder's own length, not A4's.
        #expect(ESCLClient.jobXML(dpi: 300, color: .color, capabilities: letter, inputSource: .feeder)
            .contains("<pwg:Height>3300</pwg:Height>"))
    }

    @Test func sheetFedScannerIsAcceptedForDocumentsOnly() async throws {
        let xml = capabilities("""
            <scan:Adf><scan:AdfSimplexInputCaps><scan:MaxWidth>2550</scan:MaxWidth><scan:MaxHeight>4200</scan:MaxHeight>\(feeder)
            </scan:AdfSimplexInputCaps></scan:Adf>
            """)
        let caps = try ESCLClient.capabilities(xml: xml)
        #expect(!caps.hasPlaten)
        #expect(caps.hasFeeder)
        let client = ESCLClient(baseURL: URL(string: "http://sheetfed.test/eSCL")!, scannerID: "sheetfed.test")
        await #expect(throws: ESCLError.self) { try await client.scanPlaten(dpi: 300, color: .color, capabilities: caps) }
        // An answer with neither glass nor feeder is still not a scanner.
        #expect(throws: ESCLError.self) { try ESCLClient.capabilities(xml: capabilities("<pwg:Version>2.0</pwg:Version>")) }
    }
}
