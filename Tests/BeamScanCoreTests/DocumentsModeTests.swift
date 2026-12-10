import CoreGraphics
import Foundation
import Synchronization
import Testing
@testable import BeamScanCore

struct DocumentsModeTests {
    private func capabilities() throws -> ScannerCapabilities {
        let url = try #require(Bundle.module.url(forResource: "ScannerCapabilities", withExtension: "xml", subdirectory: "Fixtures/HP"))
        return try ScannerCapabilities(xml: String(contentsOf: url, encoding: .utf8))
    }

    @Test func feederCapabilitiesAndJob() throws {
        let caps = try capabilities()
        try Documents.validateFeeder(caps)
        #expect(caps.platenResolutions.max() == 1200)
        #expect(caps.feederResolutions.max() == 600)
        #expect(Documents.feederDPI(capabilities: caps) == 300)
        #expect(Documents.feederDPI(1200, capabilities: caps) == 600)
        #expect(Documents.feederDPI(Int.min, capabilities: caps) == caps.feederResolutions.min())
        let xml = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps, inputSource: .feeder)
        #expect(xml.contains("<pwg:InputSource>Feeder</pwg:InputSource>"))
        #expect(xml.contains("<pwg:Width>\(Glass.a4WidthUnits)</pwg:Width>"))
        #expect(xml.contains("<pwg:Height>\(Glass.a4HeightUnits)</pwg:Height>"))
        #expect(xml.contains("<scan:XResolution>300</scan:XResolution>"))
        #expect(xml.contains("<scan:Intent>Document</scan:Intent>"))
        var textCaps = caps
        textCaps.feederIntents = ["TextAndGraphic"]
        #expect(ESCLClient.jobXML(dpi: 1200, color: .gray, capabilities: textCaps, inputSource: .feeder)
            .contains("<scan:Intent>TextAndGraphic</scan:Intent>"))
        #expect(ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps)
            .contains("<pwg:InputSource>Platen</pwg:InputSource>"))
    }

    @Test func adjustmentsClampedAndNormalOmitted() throws {
        let caps = try capabilities()
        let brightness = try #require(caps.brightnessSupport)
        let contrast = try #require(caps.contrastSupport)
        #expect(brightness.min == 0 && brightness.max == 2000 && brightness.normal == 1000)
        #expect(contrast.min == 0 && contrast.max == 2000 && contrast.normal == 1000)
        for source in [ScanInputSource.platen, .feeder] {
            let xml = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps, inputSource: source,
                                        brightness: Int.min, contrast: Int.max)
            #expect(xml.contains("<scan:Brightness>0</scan:Brightness>"))
            #expect(xml.contains("<scan:Contrast>2000</scan:Contrast>"))
            let normal = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps, inputSource: source,
                                           brightness: 1000, contrast: 1000)
            #expect(!normal.contains("<scan:Brightness>"))
            #expect(!normal.contains("<scan:Contrast>"))
        }
        let unsupported = ESCLClient.jobXML(dpi: 300, color: .color, capabilities: .fallback, brightness: 20, contrast: 20)
        #expect(!unsupported.contains("<scan:Brightness>"))
        #expect(!unsupported.contains("<scan:Contrast>"))
        let invalid = ScannerCapabilities(xml: """
        <Capabilities><BrightnessSupport><Min>2000</Min><Max>0</Max><Normal>1000</Normal></BrightnessSupport>
        <ContrastSupport><Min>0</Min><Max>2000</Max><Normal>3000</Normal></ContrastSupport></Capabilities>
        """)
        #expect(invalid.brightnessSupport == nil && invalid.contrastSupport == nil)
    }

    @Test func feederStates() throws {
        for state in [ADFState.loaded, .empty, .jam, .doorOpen] {
            let status = ScannerStatus(xml: Self.statusXML(state))
            #expect(status.adfState == state)
            #expect(status.adfLoaded == (state == .loaded ? true : state == .empty ? false : nil))
            if state == .jam || state == .doorOpen {
                #expect(throws: DocumentsError.self) { try Documents.checkADF(status) }
            } else {
                try Documents.checkADF(status)
            }
        }
        #expect(ScannerStatus(xml: "<Status><State>Idle</State><AdfState>Unknown</AdfState></Status>").adfState == nil)
    }

    @Test func fetchesPagesUntil404() async throws {
        let host = "documents-pages.test"
        let jpeg = try Fixture.jpeg()
        let script = Script([.http(200, ["Content-Type": "image/jpeg"], jpeg),
                             .http(200, ["Content-Type": "image/jpeg"], jpeg), .http(404, [:], Data())])
        let client = Self.client(host: host, script: script)
        let pages = Mutex<[Data]>([])
        try await client.scanFeeder(color: .color, capabilities: capabilities(), brightness: 1200) { data in
            pages.withLock { $0.append(data) }
        }
        #expect(pages.withLock { $0 } == [jpeg, jpeg])
        let requests = StubProtocol.requests(host: host)
        #expect(requests.filter { $0.url?.lastPathComponent == "NextDocument" }.count == 3)
        #expect(requests.filter { $0.httpMethod == "POST" }.count == 1)
        let post = try #require(requests.first { $0.httpMethod == "POST" })
        #expect(post.timeoutInterval == ESCLClient.multiPageTimeout)
        // URLSession may stream the HTTP body rather than retain it in httpBody.
        #expect(requests.allSatisfy { $0.url?.host() == host })
    }

    @Test func emptyFeederDoesNotCreateJob() async throws {
        let host = "documents-empty.test"
        let client = Self.client(host: host, script: Script([.http(404, [:], Data())]), state: .empty)
        await #expect(throws: DocumentsError.self) { try await client.scanFeeder(color: .color, capabilities: capabilities()) { _ in } }
        #expect(StubProtocol.requests(host: host).allSatisfy { $0.httpMethod != "POST" })
    }

    @Test func faultAfterPageKeepsPageAndDeletesJob() async throws {
        let host = "documents-jam.test"
        let jpeg = try Fixture.jpeg()
        let delivered = Mutex(0)
        let status = Mutex(ADFState.loaded)
        let script = Script([.http(200, ["Content-Type": "image/jpeg"], jpeg), .http(503, [:], Data())])
        StubProtocol.install(host: host) { request in
            if request.httpMethod == "POST" { return .http(201, ["Location": "/eSCL/ScanJobs/1"], Data()) }
            if request.httpMethod == "DELETE" { return .http(200, [:], Data()) }
            if request.url?.lastPathComponent == "ScannerStatus" {
                return .http(200, [:], Data(Self.statusXML(status.withLock { $0 }).utf8))
            }
            return script.next()
        }
        let client = ESCLClient(baseURL: URL(string: "http://\(host)/eSCL")!, session: StubProtocol.session(), sleep: { _ in })
        await #expect(throws: DocumentsError.self) {
            try await client.scanFeeder(color: .color, capabilities: capabilities()) { _ in
                delivered.withLock { $0 += 1 }
                status.withLock { $0 = .jam }
            }
        }
        #expect(delivered.withLock { $0 } == 1)
        #expect(StubProtocol.requests(host: host).contains { $0.httpMethod == "DELETE" })
    }

    @Test func documentLayoutKeepsRealSizeAndRotation() throws {
        let image = try ImageLoader.load(Fixture.jpeg(), dpi: 300)
        let layout = Documents.layout(for: image)
        #expect(layout.page == CGSize(width: 297, height: 210))
        #expect(layout.scale == 1)
        #expect(layout.frames.first?.size == image.sizeInMillimeters)
        let rotated = try #require(image.rotatedClockwise())
        #expect(Documents.layout(for: rotated).frames.first?.size == rotated.sizeInMillimeters)
    }

    /// A scan that does not fit the paper is scaled down whole; Fill grows it to the paper, keeping its shape.
    @Test func documentLayoutFitsThePaper() {
        let a4 = PageLayout.a4
        let onLetter = PageLayout(documentSize: a4, page: Paper.letter.size)
        #expect(onLetter.scale < 1)
        #expect(onLetter.frames[0].height <= PageLayout.letter.height + 0.001)
        let onA5 = PageLayout(documentSize: a4, page: Paper.a5.size)
        #expect(abs(onA5.frames[0].width - PageLayout.a5.width) < 0.01 || abs(onA5.frames[0].height - PageLayout.a5.height) < 0.01)
        let receipt = CGSize(width: 80, height: 150)
        #expect(PageLayout(documentSize: receipt, page: a4).scale == 1)
        let filled = PageLayout(documentSize: receipt, page: a4, fillsPage: true)
        #expect(filled.scale > 1)
        #expect(abs(filled.frames[0].height - a4.height) < 0.01)
        #expect(abs(filled.frames[0].width / filled.frames[0].height - receipt.width / receipt.height) < 0.001)
    }

    @Test func documentPDFHasOneA4PagePerImage() throws {
        let image = try ImageLoader.load(Fixture.jpeg(), dpi: 300)
        let rotated = try #require(image.rotatedClockwise())
        let url = FileManager.default.temporaryDirectory.appending(path: "documents-\(UUID().uuidString).pdf")
        defer { try? FileManager.default.removeItem(at: url) }
        try PDFComposer.write(pages: [([image], Documents.layout(for: image)),
                                      ([rotated], Documents.layout(for: rotated))], to: url)
        let pdf = try #require(CGPDFDocument(url as CFURL))
        #expect(pdf.numberOfPages == 2)
        let first = try #require(pdf.page(at: 1)).getBoxRect(.mediaBox)
        let second = try #require(pdf.page(at: 2)).getBoxRect(.mediaBox)
        let points = Units.pointsPerInch / Units.millimetresPerInch
        #expect(abs(first.width - 297 * points) < 0.01)
        #expect(abs(first.height - 210 * points) < 0.01)
        #expect(abs(second.width - 210 * points) < 0.01)
        #expect(abs(second.height - 297 * points) < 0.01)
    }

    private static func statusXML(_ state: ADFState) -> String {
        """
        <scan:ScannerStatus xmlns:scan='x'><scan:State>Idle</scan:State>
        <scan:AdfState>\(state.rawValue)</scan:AdfState></scan:ScannerStatus>
        """
    }

    private static func client(host: String, script: Script, state: ADFState = .loaded) -> ESCLClient {
        StubProtocol.install(host: host) { request in
            if request.url?.lastPathComponent == "ScannerStatus" { return .http(200, [:], Data(statusXML(state).utf8)) }
            if request.httpMethod == "POST" { return .http(201, ["Location": "/eSCL/ScanJobs/1"], Data()) }
            if request.httpMethod == "DELETE" { return .http(200, [:], Data()) }
            return script.next()
        }
        return ESCLClient(baseURL: URL(string: "http://\(host)/eSCL")!, requestTimeout: ESCLClient.multiPageTimeout,
                          session: StubProtocol.session(), sleep: { _ in })
    }
}
