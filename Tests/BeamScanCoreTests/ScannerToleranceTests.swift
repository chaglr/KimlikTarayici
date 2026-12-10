import CoreGraphics
import CryptoKit
import Foundation
import Testing
@testable import BeamScanCore

struct ScannerToleranceTests {
    @Test func secureDiscoveryAndManualURLs() {
        #expect(ScannerService.baseURL(host: "scanner.local.", port: 443, resourcePath: "/scan/eSCL/",
                                       serviceType: "_uscans._tcp")?.absoluteString == "https://scanner.local:443/scan/eSCL")
        #expect(ScannerService.manualBaseURL("https://192.168.1.2")?.absoluteString == "https://192.168.1.2/eSCL")
    }

    @Test(arguments: ["10.0.0.1", "10.255.255.255", "172.16.0.1", "172.31.255.255", "192.168.1.2",
                      "169.254.0.1", "fe80::1", "febf::1", "fc00::1", "fdff::1", "Scanner.LOCAL.", "[fe80::1%en0]"])
    func localHosts(host: String) {
        #expect(ScannerTLS.isPrivateHost(host))
    }

    @Test(arguments: ["8.8.8.8", "172.15.255.255", "172.32.0.0", "192.169.0.1", "169.253.0.1", "127.0.0.1",
                      "fe7f::1", "fec0::1", "2001:db8::1", "::1", "::ffff:192.168.1.1", "example.com",
                      "scanner.local.example.com", "local", "", "10.1.2.999"])
    func publicHosts(host: String) {
        #expect(!ScannerTLS.isPrivateHost(host))
    }

    @Test func persistentPinsArePerScanner() throws {
        let name = "ScannerTLS-tests-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let certificate = Data("first certificate".utf8)
        #expect(ScannerTLS.accept(certificate: certificate, scannerID: "scanner-a", defaults: defaults))
        let reopened = try #require(UserDefaults(suiteName: name))
        #expect(ScannerTLS.accept(certificate: certificate, scannerID: "scanner-a", defaults: reopened))
        #expect(!ScannerTLS.accept(certificate: Data("changed".utf8), scannerID: "scanner-a", defaults: reopened))
        #expect(ScannerTLS.accept(certificate: Data("changed".utf8), scannerID: "scanner-b", defaults: defaults))
        let hash = SHA256.hash(data: certificate).map { String(format: "%02x", $0) }.joined()
        #expect(defaults.string(forKey: "scannerCertificateSHA256.scanner-a") == hash)
    }

    @Test func forgettingAPinLetsTheNewCertificateIn() throws {
        let name = "ScannerTLS-forget-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(ScannerTLS.accept(certificate: Data("old".utf8), scannerID: "a", defaults: defaults))
        #expect(ScannerTLS.accept(certificate: Data("other".utf8), scannerID: "b", defaults: defaults))
        #expect(!ScannerTLS.accept(certificate: Data("new".utf8), scannerID: "a", defaults: defaults))
        ScannerTLS.forgetPin(scannerID: "a", defaults: defaults)
        #expect(ScannerTLS.accept(certificate: Data("new".utf8), scannerID: "a", defaults: defaults))
        #expect(!ScannerTLS.accept(certificate: Data("changed".utf8), scannerID: "b", defaults: defaults))
    }

    @Test func platenPrefersJPEGThenPNGThenPDF() {
        var caps = ScannerCapabilities.fallback
        caps.documentFormats = ["application/pdf"]
        #expect(ESCLClient.jobXML(dpi: 300, color: .color, capabilities: caps)
            .contains("<pwg:DocumentFormat>application/pdf</pwg:DocumentFormat>"))
        caps.documentFormats.append("image/png")
        #expect(caps.platenDocumentFormat == "image/png")
        caps.documentFormats.append("IMAGE/JPEG")
        #expect(caps.platenDocumentFormat == "image/jpeg")
        // A scanner offering only formats Beam Scan cannot read has no preferred format.
        #expect(ScannerCapabilities.preferredFormat(["application/octet-stream", "image/tiff"]) == nil)
    }

    @Test func scanAtAnotherResolutionIsResampledToTheRequestedOne() throws {
        // Asked for 300 dpi of a 2 × 1 inch area; the scanner sent it at 150 dpi.
        let area = CGRect(x: 0, y: 0, width: 600, height: 300)
        let context = try #require(ScanImage.makeContext(width: 300, height: 150))
        context.setFillColor(gray: 0.5, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 300, height: 150))
        let grey = try #require(context.makeImage())
        let low = try #require(ScanImage(cgImage: grey, dpi: 150).jpegData())
        let fitted = try ImageLoader.load(ESCLClient.fitted(low, area: area, dpi: 300, hasRegion: true), dpi: 300)
        #expect(fitted.pixelSize == CGSize(width: 600, height: 300))

        // A smaller area at the right resolution (different factors per axis) is left as it is.
        let partial = try #require(ScanImage(cgImage: grey, dpi: 300).jpegData())
        #expect(try ESCLClient.fitted(partial, area: CGRect(x: 0, y: 0, width: 300, height: 600), dpi: 300, hasRegion: false) == partial)
    }

    @Test func feederFallsBackToThePlatenFormats() {
        var caps = ScannerCapabilities.fallback
        caps.documentFormats = ["image/png"]
        #expect(caps.feederDocumentFormat == "image/png")
        caps.feederDocumentFormats = ["application/pdf"]
        #expect(caps.feederDocumentFormat == "application/pdf")
    }

    @Test func ignoredRegionUsesTopLeftOffsetsAndDPI() throws {
        let context = try #require(ScanImage.makeContext(width: 1200, height: 1600))
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 1200, height: 1600))
        // The bright patch lies inside the requested region, away from the glass origin.
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 200, y: 1200, width: 400, height: 200))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 600)
        let area = CGRect(x: 100, y: 100, width: 200, height: 100)
        let crop = try #require(image.croppingIgnoredRegion(area))
        #expect(crop.pixelSize == CGSize(width: 400, height: 200))
        #expect(crop.dpi == 600)
        let bytes = try #require(crop.cgImage.dataProvider?.data) as Data
        #expect(bytes.first == 255)
        #expect(crop.croppingIgnoredRegion(area) == nil)
        #expect(image.croppingIgnoredRegion(CGRect(x: 0, y: 0, width: 600, height: 800)) == nil)
        #expect(image.croppingIgnoredRegion(CGRect(x: 1000, y: 0, width: 100, height: 100)) == nil)
    }

    @Test func regionSizeToleranceDoesNotRecrop() throws {
        let context = try #require(ScanImage.makeContext(width: 410, height: 205))
        let image = ScanImage(cgImage: try #require(context.makeImage()), dpi: 300)
        #expect(image.croppingIgnoredRegion(CGRect(x: 20, y: 20, width: 400, height: 200)) == nil)
    }
}
