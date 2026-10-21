import Testing
@testable import KimlikTarayici

// Behaviour: when a printer announces both _uscan (HTTP) and _uscans (HTTPS), discovery keeps the HTTPS one.
// Module: KimlikTarayici, ScannerDiscovery.preferred. Existing tests in this target: CardNameTests, DocumentsRestoreTests.
// Instruction: "devam et".

@Test func secureAnnouncementWinsOverPlainHTTPForTheSamePrinter() {
    let plain = ScannerDiscovery.Scanner(id: "p1", name: "HP", type: "_uscan._tcp", domain: "local.", resourcePath: "eSCL")
    let secure = ScannerDiscovery.Scanner(id: "p1", name: "HP", type: "_uscans._tcp", domain: "local.", resourcePath: "eSCL")
    #expect(ScannerDiscovery.preferred(["_uscan._tcp": [plain], "_uscans._tcp": [secure]]).map(\.type) == ["_uscans._tcp"])
    #expect(ScannerDiscovery.preferred(["_uscan._tcp": [plain]]).map(\.type) == ["_uscan._tcp"])
}
