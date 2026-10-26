import CryptoKit
import Darwin
import Foundation
import Security
import Synchronization

/// Local-only trust on first use. Numeric addresses are parsed, never resolved through DNS.
public enum ScannerTLS {
    /// Reuse connections per scanner identity, so one scanner cannot bypass another's first-use pin
    /// by borrowing its already authenticated TLS connection.
    private static let sessions = Mutex<[String: URLSession]>([:])

    static func session(for scannerID: String) -> URLSession {
        sessions.withLock { sessions in
            if let session = sessions[scannerID] { return session }
            let configuration = URLSessionConfiguration.ephemeral
            configuration.waitsForConnectivity = false
            if scannerID == DemoScanner.scannerID { configuration.protocolClasses = [DemoScannerProtocol.self] }
            let session = URLSession(configuration: configuration)
            sessions[scannerID] = session
            return session
        }
    }

    public static func isPrivateHost(_ host: String) -> Bool {
        var host = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if host.hasSuffix(".") { host.removeLast() }
        if host.hasSuffix(".local"), host.count > 6 { return true }
        host = host.components(separatedBy: "%").first ?? host
        var ipv4 = in_addr()
        if inet_pton(AF_INET, host, &ipv4) == 1 {
            let value = UInt32(bigEndian: ipv4.s_addr)
            return value >> 24 == 10 || value >> 20 == 0xAC1 || value >> 16 == 0xC0A8 || value >> 16 == 0xA9FE
        }
        var ipv6 = in6_addr()
        guard inet_pton(AF_INET6, host, &ipv6) == 1 else { return false }
        return withUnsafeBytes(of: ipv6) { bytes in
            bytes[0] & 0xFE == 0xFC || (bytes[0] == 0xFE && bytes[1] & 0xC0 == 0x80)
        }
    }

    private static let pinLock = Mutex(())
    private static let pinKeyPrefix = "scannerCertificateSHA256."

    /// Forgets the saved fingerprint so the next certificate is trusted on first use again. Only for a scanner
    /// the user has verified: a changed certificate is otherwise a reason to refuse the connection.
    public static func forgetPin(scannerID: String, defaults: UserDefaults = .standard) {
        pinLock.withLock { _ in defaults.removeObject(forKey: pinKeyPrefix + scannerID) }
    }

    /// Atomically stores the first SHA-256 fingerprint; subsequent certificates must match it.
    public static func accept(certificate: Data, scannerID: String, defaults: UserDefaults = .standard) -> Bool {
        let digest = SHA256.hash(data: certificate).map { String(format: "%02x", $0) }.joined()
        let key = pinKeyPrefix + scannerID
        return pinLock.withLock { _ in
            if let stored = defaults.string(forKey: key) { return stored == digest }
            defaults.set(digest, forKey: key)
            return true
        }
    }
}

/// Each request carries its scanner identity, including requests sharing the eSCL session.
final class ScannerTrustDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    let scannerID: String
    private let changed = Mutex(false)
    var certificateChanged: Bool { changed.withLock { $0 } }

    init(scannerID: String) { self.scannerID = scannerID }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        guard ScannerTLS.isPrivateHost(challenge.protectionSpace.host),
              let trust = challenge.protectionSpace.serverTrust,
              let certificates = SecTrustCopyCertificateChain(trust) as? [SecCertificate], let leaf = certificates.first else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        guard ScannerTLS.accept(certificate: SecCertificateCopyData(leaf) as Data, scannerID: scannerID) else {
            changed.withLock { $0 = true }
            completionHandler(.cancelAuthenticationChallenge, nil)
            return
        }
        completionHandler(.useCredential, URLCredential(trust: trust))
    }

    /// Redirects cannot downgrade TLS or switch origin and expose scan data to another host.
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        let original = task.originalRequest?.url
        let sameOrigin = original?.scheme == request.url?.scheme && original?.host == request.url?.host
            && original?.port == request.url?.port
        completionHandler(sameOrigin ? request : nil)
    }
}
