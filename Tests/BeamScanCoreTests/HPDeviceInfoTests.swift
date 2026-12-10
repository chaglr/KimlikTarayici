import Foundation
import Testing
@testable import BeamScanCore

struct HPDeviceInfoTests {
    private func fixture(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "xml", subdirectory: "Fixtures/HP"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    @Test func fixtureDetails() throws {
        let info = try HPPrinterStatus(
            statusXML: fixture("ProductStatusDyn"), consumablesXML: fixture("ConsumableConfigDyn"),
            powerXML: fixture("ProductConfigDyn")
        )
        #expect(info.isInPowerSave)
        #expect(info.inkLevels.map(\.label) == ["CMY", "K"])
        #expect(info.inkLevels.map(\.percent) == [40, 90])
        #expect(info.inkLevels.map(\.state) == ["ok", "ok"])
        #expect(info.power?.sleepAfterMinutes == 5)
        #expect(info.power?.autoOffAfterMinutes == 120)
        #expect(info.power?.autoOffEnabled == true)
    }

    // Read from an OfficeJet 5200: it installs updates itself and has none waiting.
    @Test func firmwareVersionAndUpdateState() throws {
        let firmware = try #require(HPPrinterStatus.parseFirmware(
            config: fixture("ProductConfigDyn"), update: fixture("FirmwareUpdateDyn")
        ))
        #expect(firmware.version == "VERPLSPP1N003.2421A.00")
        #expect(firmware.date == Date(timeIntervalSince1970: 1_716_249_600))
        #expect(firmware.installsUpdates == true)
        #expect(!firmware.updateAvailable)
        let waiting = try fixture("FirmwareUpdateDyn")
            .replacingOccurrences(of: "<fwudyn:Status>idle", with: "<fwudyn:Status>available")
            .replacingOccurrences(of: "<fwudyn:AutomaticUpdate>enabled", with: "<fwudyn:AutomaticUpdate>disabled")
        let available = try #require(HPPrinterStatus.parseFirmware(config: fixture("ProductConfigDyn"), update: waiting))
        #expect(available.updateAvailable)
        #expect(available.installsUpdates == false)
        // Without the update endpoint the version is still shown; without a version there is nothing.
        #expect(try HPPrinterStatus.parseFirmware(config: fixture("ProductConfigDyn"), update: "")?.installsUpdates == nil)
        #expect(HPPrinterStatus.parseFirmware(config: "", update: try fixture("FirmwareUpdateDyn")) == nil)
    }

    @Test func allKnownCategories() throws {
        let categories = HPPrinterStatus.parseCategories(try fixture("ProductStatusCap"))
        #expect(!categories.isEmpty)
        for category in categories {
            if case .unknown = category { Issue.record("Fixture category should be known") }
        }
    }

    @Test func unknownAndNamespaces() {
        let info = HPPrinterStatus(statusXML: """
            <Status xmlns="urn:test"><StatusCategory>futureStatus</StatusCategory>
            <StatusCategory>ready</StatusCategory><StatusCategory>ready</StatusCategory></Status>
            """)
        #expect(info.categories == [.unknown("futureStatus"), .ready])
        #expect(!info.isInPowerSave)
    }

    @Test(arguments: ["", "garbage", "<root/>"])
    func absentDetails(_ xml: String) {
        let info = HPPrinterStatus(statusXML: xml, consumablesXML: xml, powerXML: xml)
        #expect(info.isEmpty)
        #expect(info.power == nil)
    }

    @Test func durationParsing() {
        #expect(HPPrinterStatus.durationMinutes("5minutes") == 5)
        #expect(HPPrinterStatus.durationMinutes("2hours") == 120)
        #expect(HPPrinterStatus.durationMinutes(" 1hour\n") == 60)
        #expect(HPPrinterStatus.durationMinutes("1minute") == 1)
        for raw in ["", "never", "0minutes", "-5minutes", "1.5hours", "2hoursjunk", "999999999999999999hours"] {
            #expect(HPPrinterStatus.durationMinutes(raw) == nil)
        }
    }

    @Test func invalidInkAndDisabledPower() {
        let xml = """
            <root><ConsumableInfo><ConsumableLabelCode>K</ConsumableLabelCode>
            <ConsumablePercentageLevelRemaining>101</ConsumablePercentageLevelRemaining></ConsumableInfo>
            <AutoOffTimeSetting>disabled</AutoOffTimeSetting><AutoOffTime>never</AutoOffTime></root>
            """
        #expect(HPPrinterStatus.parseInkLevels(xml).isEmpty)
        #expect(HPPrinterStatus.parsePowerSettings(xml)?.autoOffEnabled == false)
        #expect(HPPrinterStatus.parsePowerSettings(xml)?.autoOffAfterMinutes == nil)
    }

    @Test func fetchUsesOnlyGETOnWebOrigin() async throws {
        let host = "hpdetails.test"
        let status = try fixture("ProductStatusDyn")
        let ink = try fixture("ConsumableConfigDyn")
        let power = try fixture("ProductConfigDyn")
        StubProtocol.install(host: host) { request in
            let xml = switch request.url?.lastPathComponent {
            case "ProductStatusDyn.xml": status
            case "ConsumableConfigDyn.xml": ink
            case "ProductConfigDyn.xml": power
            default: ""
            }
            return .http(200, [:], Data(xml.utf8))
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        let client = HPDeviceInfoClient(baseURL: URL(string: "http://\(host):8080/eSCL")!, session: session)
        let info = await client.fetch()
        #expect(info?.isInPowerSave == true)
        #expect(info?.inkLevels.map(\.percent) == [40, 90])
        let requests = StubProtocol.requests(host: host)
        #expect(requests.count == 4)
        #expect(requests.allSatisfy {
            $0.httpMethod == "GET" && $0.url?.scheme == "http" && $0.url?.port == nil && $0.timeoutInterval == 3
                && ($0.url?.path.hasPrefix("/DevMgmt/") == true || $0.url?.path == "/FirmwareUpdate/FirmwareUpdateDyn.xml")
        })
    }

    @Test func partialEndpointSupport() async {
        let host = "hp-partial.test"
        StubProtocol.install(host: host) { request in
            if request.url?.lastPathComponent == "ProductStatusDyn.xml" {
                return .http(200, [:], Data("<Status><StatusCategory>ready</StatusCategory></Status>".utf8))
            }
            return .http(404, [:], Data())
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        let client = HPDeviceInfoClient(baseURL: URL(string: "http://\(host):8080/eSCL")!, session: session)
        let info = await client.fetch()
        #expect(info?.categories == [.ready])
        #expect(info?.inkLevels.isEmpty == true)
        #expect(info?.power == nil)
    }

    @Test(arguments: ["missing", "timeout", "garbage", "declaredOversize", "streamedOversize"])
    func unsupportedEndpoints(_ kind: String) async {
        let host = "hp-\(kind.lowercased()).test"
        StubProtocol.install(host: host) { _ in
            switch kind {
            case "missing": .http(404, [:], Data())
            case "timeout": .fail(.timedOut)
            case "declaredOversize": .http(200, ["Content-Length": "1000001"], Data())
            case "streamedOversize": .http(200, [:], Data(repeating: 32, count: HPDeviceInfoClient.maxXMLBytes + 1))
            default: .http(200, [:], Data("garbage".utf8))
            }
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        let client = HPDeviceInfoClient(baseURL: URL(string: "http://\(host):8080/eSCL")!, session: session)
        #expect(await client.fetch() == nil)
    }
}
