import CoreGraphics
import Foundation
import Testing
@testable import BeamScanCore

/// URLProtocol that answers from a per-host handler, so tests can run in parallel without a network.
final class StubProtocol: URLProtocol, @unchecked Sendable {
    enum Reply {
        case http(Int, [String: String], Data)
        case fail(URLError.Code)
    }

    nonisolated(unsafe) private static var handlers: [String: @Sendable (URLRequest) -> Reply] = [:]
    nonisolated(unsafe) private static var log: [String: [URLRequest]] = [:]
    private static let lock = NSLock()

    static func install(host: String, handler: @escaping @Sendable (URLRequest) -> Reply) {
        lock.withLock { handlers[host] = handler; log[host] = [] }
    }

    static func requests(host: String) -> [URLRequest] { lock.withLock { log[host] ?? [] } }

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override static func canInit(with request: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let host = request.url?.host() ?? ""
        let handler = Self.lock.withLock { () -> (@Sendable (URLRequest) -> Reply)? in
            Self.log[host, default: []].append(request)
            return Self.handlers[host]
        }
        switch handler?(request) ?? .fail(.cannotFindHost) {
        case .fail(let code):
            client?.urlProtocol(self, didFailWithError: URLError(code))
        case .http(let status, let headers, let body):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}

/// Records requested sleeps instead of waiting.
final class SleepLog: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [Double] = []
    var seconds: [Double] { lock.withLock { values } }
    var sleeper: @Sendable (Duration) async throws -> Void {
        { [self] duration in
            let parts = duration.components
            lock.withLock { values.append(Double(parts.seconds) + Double(parts.attoseconds) / 1e18) }
        }
    }
}

/// Sequence of canned replies; the last one repeats.
final class Script: @unchecked Sendable {
    private let lock = NSLock()
    private var replies: [StubProtocol.Reply]
    init(_ replies: [StubProtocol.Reply]) { self.replies = replies }
    func next() -> StubProtocol.Reply {
        lock.withLock { replies.count > 1 ? replies.removeFirst() : replies[0] }
    }
}

enum Fixture {
    static func jpeg() throws -> Data {
        let context = try #require(ScanImage.makeContext(width: 64, height: 48))
        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let image = try #require(context.makeImage())
        return try #require(ScanImage(cgImage: image, dpi: 300).jpegData())
    }

    static let prefixedCapabilities = """
    <?xml version="1.0" encoding="UTF-8"?>
    <scan:ScannerCapabilities xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm"
        xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03">
      <pwg:Version>2.63</pwg:Version>
      <pwg:MakeAndModel>HP Smart Tank</pwg:MakeAndModel>
      <scan:Platen>
        <scan:PlatenInputCaps>
          <scan:MinWidth>16</scan:MinWidth>
          <scan:MaxWidth>2550</scan:MaxWidth>
          <scan:MaxHeight>3507</scan:MaxHeight>
          <scan:SettingProfiles>
            <scan:SettingProfile>
              <scan:ColorModes>
                <scan:ColorMode>BlackAndWhite1</scan:ColorMode>
                <scan:ColorMode>Grayscale8</scan:ColorMode>
                <scan:ColorMode>RGB24</scan:ColorMode>
              </scan:ColorModes>
              <scan:DocumentFormats>
                <pwg:DocumentFormat>application/pdf</pwg:DocumentFormat>
                <pwg:DocumentFormat>image/jpeg</pwg:DocumentFormat>
                <scan:DocumentFormatExt>image/jpeg</scan:DocumentFormatExt>
              </scan:DocumentFormats>
              <scan:SupportedResolutions>
                <scan:DiscreteResolutions>
                  <scan:DiscreteResolution>
                    <scan:XResolution>200</scan:XResolution><scan:YResolution>200</scan:YResolution>
                  </scan:DiscreteResolution>
                  <scan:DiscreteResolution>
                    <scan:XResolution>600</scan:XResolution><scan:YResolution>600</scan:YResolution>
                  </scan:DiscreteResolution>
                </scan:DiscreteResolutions>
              </scan:SupportedResolutions>
            </scan:SettingProfile>
          </scan:SettingProfiles>
        </scan:PlatenInputCaps>
      </scan:Platen>
      <scan:Adf><scan:AdfSimplexInputCaps><scan:MaxWidth>2550</scan:MaxWidth><scan:MaxHeight>4200</scan:MaxHeight>
        <scan:XResolution>1200</scan:XResolution></scan:AdfSimplexInputCaps></scan:Adf>
    </scan:ScannerCapabilities>
    """

    static let defaultNamespaceCapabilities = """
    <ScannerCapabilities xmlns="http://schemas.hp.com/imaging/escl/2011/05/03" xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm">
      <pwg:Version>2.1</pwg:Version>
      <Platen><PlatenInputCaps>
        <MaxWidth>2480</MaxWidth><MaxHeight>3508</MaxHeight>
        <SettingProfiles><SettingProfile>
          <ColorModes><ColorMode><![CDATA[RGB24]]></ColorMode></ColorModes>
          <SupportedResolutions><ResolutionRange>
            <XResolution><Min>100</Min><Max>600</Max><Normal>300</Normal><Step>100</Step></XResolution>
            <YResolution><Min>100</Min><Max>600</Max><Normal>300</Normal><Step>100</Step></YResolution>
          </ResolutionRange></SupportedResolutions>
        </SettingProfile></SettingProfiles>
      </PlatenInputCaps></Platen>
    </ScannerCapabilities>
    """
}

@Suite("ESCLRobustness")
struct ESCLRobustnessTests {
    private func make(
        _ host: String, sleeps: SleepLog = SleepLog(), handler: @escaping @Sendable (URLRequest) -> StubProtocol.Reply
    ) -> ESCLClient {
        StubProtocol.install(host: host, handler: handler)
        return ESCLClient(
            baseURL: URL(string: "http://\(host):8080/eSCL")!, requestTimeout: 5, session: StubProtocol.session(), sleep: sleeps.sleeper
        )
    }

    private func created(_ location: String) -> StubProtocol.Reply { .http(201, ["Location": location], Data()) }

    /// Waits for the fire-and-forget DELETE.
    private func deletes(_ host: String) async -> [URLRequest] {
        for _ in 0..<100 {
            let found = StubProtocol.requests(host: host).filter { $0.httpMethod == "DELETE" }
            if !found.isEmpty { return found }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return []
    }

    // MARK: XML

    @Test func parsesPrefixedCapabilities() {
        let caps = ScannerCapabilities(xml: Fixture.prefixedCapabilities)
        #expect(caps.version == "2.63")
        #expect(caps.platenResolutions == [200, 600])
        #expect(caps.maxWidth == 2550 && caps.maxHeight == 3507)
        #expect(caps.colorModes.contains(.color) && caps.colorModes.contains(.gray))
        #expect(caps.documentFormats == ["application/pdf", "image/jpeg"])
    }

    @Test func parsesDefaultNamespaceRangeAndCDATA() {
        let caps = ScannerCapabilities(xml: Fixture.defaultNamespaceCapabilities)
        #expect(caps.version == "2.1")
        #expect(caps.platenResolutions == [100, 200, 300, 400, 600])
        #expect(caps.colorModes == [.color])
    }

    @Test func rangeWithoutStandardValuesFallsBackToBounds() {
        #expect(ScannerCapabilities.derive(min: 110, max: 130, step: 10) == [110, 130])
        #expect(ScannerCapabilities.derive(min: 75, max: 1200, step: nil) == ScannerCapabilities.standardResolutions)
    }

    @Test func garbageCapabilitiesUseFallback() {
        let caps = ScannerCapabilities(xml: "not xml <<<")
        #expect(caps.platenResolutions == ScannerCapabilities.fallback.platenResolutions)
        #expect(caps.maxWidth == Glass.a4WidthUnits)
    }

    @Test func statusParsesStateAndAdf() {
        let xml = """
        <?xml version="1.0"?>
        <scan:ScannerStatus xmlns:pwg="http://www.pwg.org/schemas/2010/12/sm" xmlns:scan="http://schemas.hp.com/imaging/escl/2011/05/03">
          <pwg:Version>2.63</pwg:Version>
          <pwg:State>
            Processing
          </pwg:State>
          <scan:AdfState>ScannerAdfLoaded</scan:AdfState>
        </scan:ScannerStatus>
        """
        let status = ScannerStatus(xml: xml)
        #expect(status.state == .processing)
        #expect(status.adfLoaded == true)
        let empty = "<s:ScannerStatus xmlns:s='x'><s:State>Idle</s:State><s:AdfState>ScannerAdfEmpty</s:AdfState></s:ScannerStatus>"
        #expect(ScannerStatus(xml: empty).adfLoaded == false)
        #expect(ScannerStatus(xml: "<ScannerStatus><State>Idle</State></ScannerStatus>").adfLoaded == nil)
    }

    @Test func unknownStateIsIdleMissingStateIsStopped() {
        #expect(ScannerState(statusXML: "<pwg:State>Warming</pwg:State>") == .idle)
        #expect(ScannerState(statusXML: "") == .stopped)
    }

    // MARK: Location

    @Test(arguments: [
        ("ScanJobs/123", "http://p1.test:8080/eSCL/ScanJobs/123"),
        ("/eSCL/ScanJobs/123", "http://p1.test:8080/eSCL/ScanJobs/123"),
        ("http://p1.test:8080/eSCL/ScanJobs/123", "http://p1.test:8080/eSCL/ScanJobs/123"),
        ("http://other.local/eSCL/ScanJobs/123", "http://p1.test:8080/eSCL/ScanJobs/123"),
        ("https://p1.test:443/eSCL/ScanJobs/123", "http://p1.test:8080/eSCL/ScanJobs/123")
    ])
    func resolvesLocation(location: String, expected: String) {
        let base = URL(string: "http://p1.test:8080/eSCL")!
        #expect(ESCLClient.resolveJobURL(location: location, baseURL: base)?.absoluteString == expected)
        let slashed = URL(string: "http://p1.test:8080/eSCL/")!
        #expect(ESCLClient.resolveJobURL(location: location, baseURL: slashed)?.absoluteString == expected)
    }

    // MARK: Scanning

    @Test func scansWithRelativeLocation() async throws {
        let jpeg = try Fixture.jpeg()
        let host = "rel.test"
        let client = make(host) { request in
            if request.httpMethod == "POST" { return .http(201, ["Location": "ScanJobs/7"], Data()) }
            let found = request.url?.path == "/eSCL/ScanJobs/7/NextDocument"
            return found ? .http(200, ["Content-Type": "image/jpeg"], jpeg) : .http(404, [:], Data())
        }
        let data = try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback)
        #expect(data == jpeg)
        #expect(StubProtocol.requests(host: host).last?.url?.path == "/eSCL/ScanJobs/7/NextDocument")
    }

    @Test func busyThenCreated() async throws {
        let jpeg = try Fixture.jpeg()
        let sleeps = SleepLog()
        let posts = Script([.http(409, [:], Data()), .http(503, ["Retry-After": "4"], Data()), created("/eSCL/ScanJobs/9")])
        let waited = WaitedBox()
        let client = make("busy.test", sleeps: sleeps) { request in
            request.httpMethod == "POST" ? posts.next() : .http(200, ["Content-Type": "image/jpeg"], jpeg)
        }
        let data = try await client.scanPlaten(dpi: 300, color: .gray, capabilities: .fallback) { waited.add($0) }
        #expect(data == jpeg)
        #expect(sleeps.seconds == [1, 4])
        #expect(waited.values == [1, 5])
    }

    @Test func busyForeverGivesUpAfterBudget() async {
        let sleeps = SleepLog()
        let client = make("stuck.test", sleeps: sleeps) { _ in .http(503, [:], Data()) }
        await #expect(throws: ESCLError.self) { try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(sleeps.seconds.reduce(0, +) <= ESCLClient.busyBudget)
        #expect(sleeps.seconds.reduce(0, +) > 40)
        #expect(StubProtocol.requests(host: "stuck.test").allSatisfy { $0.httpMethod == "POST" })
    }

    @Test func emptyOKThenImage() async throws {
        let jpeg = try Fixture.jpeg()
        let sleeps = SleepLog()
        let docs = Script([.http(200, [:], Data()), .http(503, [:], Data()), .http(200, ["Content-Type": "image/jpeg"], jpeg)])
        let client = make("empty.test", sleeps: sleeps) { request in
            request.httpMethod == "POST" ? self.created("/eSCL/ScanJobs/1") : docs.next()
        }
        #expect(try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) == jpeg)
        #expect(sleeps.seconds.count == 2)
    }

    @Test func notFoundRightAfterCreationIsRetriedThenFails() async throws {
        let sleeps = SleepLog()
        let host = "nf.test"
        let client = make(host, sleeps: sleeps) { request in
            switch request.httpMethod {
            case "POST": self.created("/eSCL/ScanJobs/2")
            case "DELETE": .http(200, [:], Data())
            default: .http(404, [:], Data())
            }
        }
        await #expect(throws: ESCLError.self) { try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(sleeps.seconds.count >= 3)
        let deleted = await deletes(host)
        #expect(deleted.first?.url?.path == "/eSCL/ScanJobs/2")
    }

    @Test func truncatedJPEGIsRejectedAndJobDeleted() async throws {
        let jpeg = try Fixture.jpeg()
        let cut = jpeg.prefix(jpeg.count / 2)
        let host = "cut.test"
        let client = make(host) { request in
            switch request.httpMethod {
            case "POST": self.created("/eSCL/ScanJobs/3")
            case "DELETE": .http(200, [:], Data())
            default: .http(200, ["Content-Type": "image/jpeg"], Data(cut))
            }
        }
        await #expect(throws: ESCLError.self) { try await client.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(await !deletes(host).isEmpty)
    }

    @Test func contentLengthMismatchIsRejected() throws {
        let jpeg = try Fixture.jpeg()
        let url = URL(string: "http://x.test/")!
        let short = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
            "Content-Type": "image/jpeg", "Content-Length": "\(jpeg.count + 10)"
        ])!
        #expect(throws: ESCLError.self) { try ESCLClient.validate(jpeg, response: short) }
        let good = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: [
            "Content-Type": "image/jpeg", "Content-Length": "\(jpeg.count)"
        ])!
        #expect(throws: Never.self) { try ESCLClient.validate(jpeg, response: good) }
        let padded = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "image/jpeg"])!
        #expect(throws: Never.self) { try ESCLClient.validate(jpeg + Data([0, 0, 0]), response: padded) }
    }

    @Test func connectionLossIsRetriedOnceForGET() async throws {
        let script = Script([.fail(.networkConnectionLost), .http(200, [:], Data("<pwg:State>Idle</pwg:State>".utf8))])
        let client = make("flaky.test") { _ in script.next() }
        #expect(try await client.status() == .idle)
        let dead = make("dead.test") { _ in .fail(.timedOut) }
        await #expect(throws: ESCLError.self) { _ = try await dead.status() }
        #expect(StubProtocol.requests(host: "dead.test").count == 2)
    }

    @Test func postConnectionLossRetriesOnlyWhenStatusShowsIdleWithoutJobs() async {
        // Status unreachable too: indeterminate, so no second POST.
        let lost = make("postlost.test") { _ in .fail(.networkConnectionLost) }
        await #expect(throws: ESCLError.self) { try await lost.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(StubProtocol.requests(host: "postlost.test").filter { $0.httpMethod == "POST" }.count == 1)
        let timeout = make("posttimeout.test") { _ in .fail(.timedOut) }
        await #expect(throws: ESCLError.self) { try await timeout.scanPlaten(dpi: 300, color: .color, capabilities: .fallback) }
        #expect(StubProtocol.requests(host: "posttimeout.test").filter { $0.httpMethod == "POST" }.count == 1)
    }

    // MARK: Region

    @Test func tinyOrOutsideRegionScansWholeGlass() {
        let caps = ScannerCapabilities.fallback
        let whole = ESCLClient.scanArea(region: nil, capabilities: caps)
        #expect(ESCLClient.scanArea(region: CGRect(x: 2478, y: 100, width: 300, height: 300), capabilities: caps) == whole)
        #expect(ESCLClient.scanArea(region: CGRect(x: 5000, y: 5000, width: 300, height: 300), capabilities: caps) == whole)
        let xml = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps, region: CGRect(x: -500, y: -500, width: 520, height: 520))
        #expect(xml.contains("<pwg:Width>2480</pwg:Width>"))
        let fine = ESCLClient.scanArea(region: CGRect(x: 100, y: 100, width: 1000, height: 600), capabilities: caps)
        #expect(fine == CGRect(x: 100, y: 100, width: 1000, height: 600))
    }
}

final class WaitedBox: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [Int] = []
    var values: [Int] { lock.withLock { stored } }
    func add(_ value: Int) { lock.withLock { stored.append(value) } }

    @Test func manualAddressesAreNormalised() {
        #expect(ScannerService.manualBaseURL("192.168.0.10")?.absoluteString == "http://192.168.0.10:8080/eSCL")
        #expect(ScannerService.manualBaseURL(" 192.168.0.10:9000/ ")?.absoluteString == "http://192.168.0.10:9000/eSCL")
        #expect(ScannerService.manualBaseURL("http://printer.local/eSCL/")?.absoluteString == "http://printer.local/eSCL")
        #expect(ScannerService.manualBaseURL("https://printer.local")?.absoluteString == "https://printer.local/eSCL")
        #expect(ScannerService.manualBaseURL("[fe80::1]")?.absoluteString == "http://[fe80::1]:8080/eSCL")
        #expect(ScannerService.manualBaseURL("ftp://printer.local") == nil)
        #expect(ScannerService.manualBaseURL("   ") == nil)
    }

    @Test func resolutionIsClampedToTheSupportedList() {
        let caps = ScannerCapabilities(version: "2.0", platenResolutions: [200, 300], maxWidth: 2550, maxHeight: 3507)
        #expect(caps.clampedDPI(1200) == 300)
        #expect(caps.clampedDPI(150) == 200)
        #expect(caps.clampedDPI(300) == 300)
        let empty = ScannerCapabilities(version: "2.0", platenResolutions: [], maxWidth: 2550, maxHeight: 3507)
        #expect(empty.clampedDPI(600) == 600)
    }
}
