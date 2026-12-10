import Foundation
import Testing
@testable import BeamScanCore

// Behaviour: ESCLClient.capabilities() rejects replies that are not eSCL, and reports a failed TLS handshake as tlsUnavailable.
// Module: BeamScanCore (ESCLClient). Existing tests: ESCLRobustnessTests.swift (uses the StubProtocol defined there).
// Instruction: "devam et".

@Suite("ESCL replies")
struct ESCLReplyTests {
    @Test func failedTLSHandshakeIsReportedAsSuch() async {
        // The caller falls back to plain HTTP only for this error; a timeout must not downgrade the connection.
        let host = "tls-fails.test"
        StubProtocol.install(host: host) { _ in .fail(.secureConnectionFailed) }
        let client = ESCLClient(
            baseURL: URL(string: "https://\(host):443/eSCL")!, session: StubProtocol.session(), sleep: { _ in }
        )
        do {
            _ = try await client.capabilities()
            Issue.record("A failed TLS handshake must throw")
        } catch ESCLError.tlsUnavailable {
            // expected
        } catch {
            Issue.record("Wrong error: \(error)")
        }
    }

    @Test func capabilitiesRejectsAReplyThatIsNotESCL() async {
        // A web page on the address must not be taken for a scanner with the default A4 glass and all modes.
        let host = "caps-not-escl.test"
        StubProtocol.install(host: host) { _ in .http(200, ["Content-Type": "text/html"], Data("<html>hello</html>".utf8)) }
        let client = ESCLClient(
            baseURL: URL(string: "http://\(host):8080/eSCL")!, session: StubProtocol.session(), sleep: { _ in }
        )
        await #expect(throws: ESCLError.self) { try await client.capabilities() }
    }
}
