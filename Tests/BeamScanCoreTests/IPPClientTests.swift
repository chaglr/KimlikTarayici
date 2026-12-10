import Foundation
import Testing
@testable import BeamScanCore

/// Builds IPP messages byte by byte for the decoder tests.
private struct IPPBuilder {
    var data = Data()

    init(status: UInt16 = 0x0000, version: [UInt8] = [0x01, 0x01]) {
        data.append(contentsOf: version)
        data.append(contentsOf: [UInt8(status >> 8), UInt8(status & 0xFF), 0, 0, 0, 1])
    }

    mutating func group(_ tag: UInt8) { data.append(tag) }

    mutating func attribute(_ tag: UInt8, _ name: String, _ value: [UInt8]) {
        let nameBytes = Array(name.utf8)
        data.append(tag)
        data.append(contentsOf: [UInt8(nameBytes.count >> 8), UInt8(nameBytes.count & 0xFF)])
        data.append(contentsOf: nameBytes)
        data.append(contentsOf: [UInt8(value.count >> 8), UInt8(value.count & 0xFF)])
        data.append(contentsOf: value)
    }

    mutating func text(_ tag: UInt8, _ name: String, _ value: String) { attribute(tag, name, Array(value.utf8)) }

    mutating func integer(_ tag: UInt8, _ name: String, _ value: Int32) {
        let raw = UInt32(bitPattern: value)
        attribute(tag, name, [UInt8(raw >> 24), UInt8(raw >> 16 & 0xFF), UInt8(raw >> 8 & 0xFF), UInt8(raw & 0xFF)])
    }

    mutating func end() { data.append(0x03) }
}

struct IPPClientTests {
    /// A printer-attributes response like an inkjet's: two markers, three reasons, an unknown tag.
    private static func sampleResponse() -> Data {
        var message = IPPBuilder()
        message.group(0x01)
        message.text(0x47, "attributes-charset", "utf-8")
        message.text(0x48, "attributes-natural-language", "en")
        message.group(0x04)
        message.integer(0x23, "printer-state", 3)
        message.text(0x44, "printer-state-reasons", "toner-low-warning")
        message.text(0x44, "", "media-empty-error")
        message.text(0x44, "", "sleep")
        message.attribute(0x7F, "vendor-extension", [0, 0, 0x40, 0, 1, 2])
        message.text(0x42, "marker-names", "Black Cartridge")
        message.text(0x42, "", "Tri-color Cartridge")
        message.text(0x42, "", "Waste Ink")
        message.integer(0x21, "marker-levels", 40)
        message.integer(0x21, "", -2)
        message.integer(0x21, "", 70)
        message.text(0x41, "marker-colors", "#000000")
        message.text(0x41, "", "#00FFFF#FF00FF#FFFF00")
        message.text(0x41, "", "none")
        message.text(0x44, "marker-types", "ink-cartridge")
        message.text(0x44, "", "ink-cartridge")
        message.text(0x44, "", "waste-ink")
        message.attribute(0x36, "printer-make-and-model", [0, 2] + Array("en".utf8) + [0, 7] + Array("Printer".utf8))
        message.end()
        return message.data
    }

    @Test func encodesGetPrinterAttributes() {
        let data = IPPMessage.getPrinterAttributesRequest(printerURI: "ipp://p.local:631/ipp/print", requestID: 7)
        var expected: [UInt8] = [0x01, 0x01, 0x00, 0x0B, 0, 0, 0, 7, 0x01]
        func attribute(_ tag: UInt8, _ name: String, _ value: String) {
            expected += [tag, 0, UInt8(name.utf8.count)] + Array(name.utf8) + [0, UInt8(value.utf8.count)] + Array(value.utf8)
        }
        attribute(0x47, "attributes-charset", "utf-8")
        attribute(0x48, "attributes-natural-language", "en")
        attribute(0x45, "printer-uri", "ipp://p.local:631/ipp/print")
        attribute(0x44, "requested-attributes", "printer-state")
        for keyword in [
            "printer-state-reasons", "marker-names", "marker-levels", "marker-colors", "marker-types", "printer-make-and-model"
        ] {
            attribute(0x44, "", keyword)
        }
        expected.append(0x03)
        #expect([UInt8](data) == expected)
    }

    @Test func decodesAttributes() throws {
        let attributes = try #require(IPPMessage.decodeResponse(Self.sampleResponse()))
        #expect(attributes.integers("printer-state") == [3])
        #expect(attributes.strings("printer-state-reasons") == ["toner-low-warning", "media-empty-error", "sleep"])
        #expect(attributes.integers("marker-levels") == [40, -2, 70])
        #expect(attributes.strings("marker-names").count == 3)
        #expect(attributes.strings("printer-make-and-model") == ["Printer"])
        #expect(attributes.values["vendor-extension"] == nil)
        #expect(attributes.strings("attributes-charset") == ["utf-8"])
    }

    @Test func detailsFromAttributes() throws {
        let attributes = try #require(IPPMessage.decodeResponse(Self.sampleResponse()))
        let details = try #require(PrinterDetails(ipp: attributes))
        #expect(details.state == .idle)
        #expect(details.isInPowerSave)
        #expect(details.attention == [.inkLow, .paperTrayEmptyOrOpen])
        #expect(details.inkLevels == [
            .init(name: "Black Cartridge", percent: 40, colorHex: "#000000"),
            .init(name: "Tri-color Cartridge", percent: nil, colorHex: "#00FFFF#FF00FF#FFFF00")
        ])
        #expect(details.inkLevels[1].colors.count == 3)
        #expect(details.inkLevels[0].colors == [.init(red: 0, green: 0, blue: 0)])
        #expect(details.makeAndModel == "Printer")
        #expect(details.power == nil)
    }

    @Test(arguments: [-1, -2, -3, 101])
    func unknownLevelsHaveNoPercent(_ level: Int) {
        let attributes = IPPAttributes(values: [
            "marker-names": [.string("K")], "marker-levels": [.integer(level)]
        ])
        #expect(PrinterDetails(ipp: attributes)?.inkLevels.first?.percent == nil)
        #expect(PrinterDetails(ipp: attributes)?.inkLevels.count == 1)
    }

    @Test func stoppedPrinterIsNotEmpty() {
        let stopped = IPPAttributes(values: ["printer-state": [.integer(5)], "printer-state-reasons": [.string("none")]])
        #expect(PrinterDetails(ipp: stopped)?.state == .stopped)
        let idle = IPPAttributes(values: ["printer-state": [.integer(3)], "printer-state-reasons": [.string("none")]])
        #expect(PrinterDetails(ipp: idle) == nil)
        #expect(PrinterDetails.State(ippValue: 4) == .processing)
        #expect(PrinterDetails.State(ippValue: 9) == nil)
    }

    @Test func reasonMapping() {
        let expected: [String: PrinterDetails.Attention?] = [
            "media-empty": .paperTrayEmptyOrOpen,
            "media-empty-error": .paperTrayEmptyOrOpen,
            "input-tray-missing-warning": .paperTrayEmptyOrOpen,
            "media-jam-error": .paperJam,
            "toner-low-report": .inkLow,
            "marker-supply-low-warning": .inkLow,
            "marker-supply-empty-error": .inkEmpty,
            "toner-empty": .inkEmpty,
            "cover-open": .doorOrCoverOpen,
            "door-open-error": .doorOrCoverOpen,
            "marker-supply-missing": .cartridgeMissing,
            "none": nil,
            "spool-area-full": nil,
            "": nil
        ]
        for (reason, attention) in expected {
            #expect(PrinterDetails.attention(forReason: reason) == attention, "\(reason)")
        }
        #expect(PrinterDetails.reasonKeyword("Cover-Open-Warning") == "cover-open")
    }

    @Test func hpStatusConvertsToDetails() {
        let status = HPPrinterStatus(
            statusXML: "<s><StatusCategory>inPowerSave</StatusCategory><StatusCategory>cartridgeLow</StatusCategory></s>",
            consumablesXML: """
                <c><ConsumableInfo><ConsumableLabelCode>K</ConsumableLabelCode>
                <ConsumablePercentageLevelRemaining>90</ConsumablePercentageLevelRemaining></ConsumableInfo></c>
                """
        )
        let details = PrinterDetails(hp: status)
        #expect(details.isInPowerSave)
        #expect(details.attention == [.inkLow])
        #expect(details.inkLevels == [.init(name: "K", percent: 90, colorHex: nil)])
        #expect(details.state == nil)
    }

    @Test func truncatedInputIsNil() {
        let full = Self.sampleResponse()
        #expect(IPPMessage.decodeResponse(full) != nil)
        for length in 0..<full.count {
            #expect(IPPMessage.decodeResponse(full.prefix(length)) == nil, "prefix \(length)")
        }
    }

    @Test func malformedInputIsNil() {
        var badStatus = IPPBuilder(status: 0x0406)
        badStatus.end()
        var badVersion = IPPBuilder(version: [0x09, 0x00])
        badVersion.end()
        var orphanValue = IPPBuilder()
        orphanValue.group(0x04)
        orphanValue.text(0x44, "", "media-jam")
        orphanValue.end()
        var oversizedLength = IPPBuilder()
        oversizedLength.group(0x04)
        oversizedLength.data.append(contentsOf: [0x44, 0xFF, 0xFF, 0x41])
        for data in [badStatus.data, badVersion.data, orphanValue.data, oversizedLength.data, Data("garbage".utf8)] {
            #expect(IPPMessage.decodeResponse(data) == nil)
        }
    }

    @Test func randomGarbageNeverTraps() {
        var generator = SystemRandomNumberGenerator()
        let valid = [UInt8](Self.sampleResponse())
        for _ in 0..<2_000 {
            var bytes = valid
            for _ in 0..<Int.random(in: 1...8, using: &generator) {
                bytes[Int.random(in: 0..<bytes.count, using: &generator)] = UInt8.random(in: 0...255, using: &generator)
            }
            _ = IPPMessage.decodeResponse(Data(bytes))
            let noise = (0..<Int.random(in: 0...64, using: &generator)).map { _ in UInt8.random(in: 0...255, using: &generator) }
            _ = IPPMessage.decodeResponse(Data(noise))
        }
    }

    @Test func pathsAndHosts() {
        #expect(IPPClient.paths(resourcePath: nil) == ["/ipp/print", "/ipp"])
        #expect(IPPClient.paths(resourcePath: "") == ["/ipp/print", "/ipp"])
        #expect(IPPClient.paths(resourcePath: "ipp/printer") == ["/ipp/printer"])
        #expect(IPPClient.urlHost("fe80::1%25en0") == "[fe80::1%25en0]")
        #expect(IPPClient.urlHost("192.168.0.10") == "192.168.0.10")
    }

    @Test func fetchPostsToPort631AndFallsBackToIppPath() async throws {
        let host = "ipp-fallback.test"
        let response = Self.sampleResponse()
        StubProtocol.install(host: host) { request in
            request.url?.path == "/ipp" ? .http(200, ["Content-Type": "application/ipp"], response) : .http(404, [:], Data())
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        let details = await IPPClient(host: host, resourcePath: nil, session: session).fetch()
        #expect(details?.inkLevels.first?.percent == 40)
        let requests = StubProtocol.requests(host: host)
        #expect(requests.map { $0.url?.absoluteString } == ["http://\(host):631/ipp/print", "http://\(host):631/ipp"])
        #expect(requests.allSatisfy {
            $0.httpMethod == "POST" && $0.value(forHTTPHeaderField: "Content-Type") == "application/ipp" && $0.timeoutInterval == 3
        })
    }

    @Test func fetchTriesPort80WhenNothingAnswersOn631() async {
        let host = "ipp-port80.test"
        let response = Self.sampleResponse()
        StubProtocol.install(host: host) { request in
            request.url?.port == 631 ? .fail(.cannotConnectToHost) : .http(200, [:], response)
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        let details = await IPPClient(host: host, resourcePath: "ipp/print", session: session).fetch()
        #expect(details?.state == .idle)
        #expect(StubProtocol.requests(host: host).compactMap { $0.url?.port } == [631, 80])
    }

    @Test func fetchRejectsOversizeAndErrors() async {
        let host = "ipp-oversize.test"
        StubProtocol.install(host: host) { _ in
            .http(200, [:], Data(repeating: 0, count: IPPClient.maxResponseBytes + 1))
        }
        let session = StubProtocol.session()
        defer { session.invalidateAndCancel() }
        #expect(await IPPClient(host: host, resourcePath: nil, session: session).fetch() == nil)
    }
}
