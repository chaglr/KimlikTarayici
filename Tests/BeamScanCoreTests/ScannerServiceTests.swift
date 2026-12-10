import Foundation
import Testing
@testable import BeamScanCore

struct ScannerServiceTests {
    private func txt(_ entries: [String]) -> Data {
        var data = Data()
        for entry in entries {
            let bytes = Data(entry.utf8)
            data.append(UInt8(bytes.count))
            data.append(bytes)
        }
        return data
    }

    @Test func parsesLengthPrefixedTXTRecord() throws {
        let parsed = ScannerService.parseTXT(txt(["txtvers=1", "rs=eSCL", "UUID=1C852A4D-B800-1F08-ABCD-0123456789AB", "flag", "rs=other"]))
        #expect(try #require(parsed["rs"]) == "eSCL")
        #expect(try #require(parsed["uuid"]) == "1C852A4D-B800-1F08-ABCD-0123456789AB")
        #expect(try #require(parsed["flag"]).isEmpty)
        #expect(parsed["txtvers"] == "1")
    }

    @Test func truncatedTXTRecordDoesNotCrash() {
        var data = txt(["rs=eSCL"])
        data.append(40)
        data.append(contentsOf: Array("ab".utf8))
        #expect(ScannerService.parseTXT(data)["rs"] == "eSCL")
        #expect(ScannerService.parseTXT(Data()).isEmpty)
    }

    @Test func resourcePathDefaultsToESCL() {
        #expect(ScannerService.resourcePath(txt: ["rs": "/eSCL/"]) == "eSCL")
        #expect(ScannerService.resourcePath(txt: ["RS": "scan/eSCL"]) == "scan/eSCL")
        #expect(ScannerService.resourcePath(txt: [:]) == "eSCL")
    }

    @Test func identifierPrefersUUID() {
        #expect(ScannerService.identifier(txt: ["uuid": "ABC-1"], name: "HP [1]") == "abc-1")
        #expect(ScannerService.identifier(txt: [:], name: "HP [1]") == "HP [1]")
    }

    @Test func buildsURLFromHostTargetAndAddresses() throws {
        let local = try #require(ScannerService.baseURL(host: "HP000000000000.local.", port: 8080, resourcePath: "eSCL"))
        #expect(local.absoluteString == "http://HP000000000000.local:8080/eSCL")
        let ipv4 = try #require(ScannerService.baseURL(host: "192.168.1.20", port: 8080, resourcePath: "/eSCL"))
        #expect(ipv4.absoluteString == "http://192.168.1.20:8080/eSCL")
        let ipv6 = try #require(ScannerService.baseURL(host: "fe80::1%en0", port: 80, resourcePath: "eSCL"))
        #expect(ipv6.absoluteString == "http://[fe80::1]:80/eSCL")
        #expect(ScannerService.baseURL(host: "", port: 8080, resourcePath: "eSCL") == nil)
        #expect(ScannerService.baseURL(host: "printer.local", port: 0, resourcePath: "eSCL") == nil)
    }

    @Test func remembersScannerAcrossRenamedInstances() throws {
        let candidates = [(id: "uuid-1", name: "HP OfficeJet Pro 8020 [1A2B3C]"), (id: "Canon", name: "Canon")]
        #expect(try #require(ScannerService.match(stored: "uuid-1", in: candidates)) == "uuid-1")
        #expect(try #require(ScannerService.match(stored: "UUID-1", in: candidates)) == "uuid-1")
        #expect(try #require(ScannerService.match(stored: "HP OfficeJet Pro 8020 [4A1E8B]", in: candidates)) == "uuid-1")
        #expect(try #require(ScannerService.match(stored: "Canon", in: candidates)) == "Canon")
        #expect(ScannerService.match(stored: "Epson", in: candidates) == nil)
    }

    @Test func devicePathCannotCarryQueryFragmentOrParentSegments() {
        // The path comes from the device's TXT record; it must not add a query, a fragment or ".." segments.
        #expect(ScannerService.resourcePath(txt: ["rs": "eSCL?admin=1#x"]) == "eSCLadmin1x")
        #expect(ScannerService.resourcePath(txt: ["rs": "eSCL/../../admin"]) == "eSCL/admin")
        #expect(ScannerService.resourcePath(txt: ["rs": "/eSCL/"]) == "eSCL")
    }

    @Test func ambiguousBaseNameMatchesNoPrinter() throws {
        // Two printers of the same model: a plain model name must not pick one of them silently.
        let twins = [(id: "uuid-a", name: "HP OfficeJet Pro 8020 [1A2B3C]"), (id: "uuid-b", name: "HP OfficeJet Pro 8020 [4A1E8B]")]
        #expect(ScannerService.match(stored: "HP OfficeJet Pro 8020", in: twins) == nil)
        #expect(try #require(ScannerService.match(stored: "HP OfficeJet Pro 8020 [4A1E8B]", in: twins)) == "uuid-b")
    }
}
