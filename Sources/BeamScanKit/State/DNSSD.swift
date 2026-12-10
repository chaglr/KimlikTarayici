import dnssd
import Foundation
import BeamScanCore

/// Async wrappers around the dns_sd C API: resolving a Bonjour service to host target, port and TXT record,
/// and looking up a host's IPv4 address. Neither opens a connection to the device.
enum DNSSD {
    struct Service: Sendable {
        /// Host target as announced, e.g. "HP000000000000.local." (trailing dot included).
        let host: String
        let port: UInt16
        let txt: [String: String]
        let interface: UInt32
    }

    static func resolve(name: String, type: String, domain: String, timeout: Duration) async throws -> Service {
        try await withTimeout(timeout) {
            try await DNSQuery<Service>().run { context, ref in
                DNSServiceResolve(&ref, 0, 0, name, type, domain, { _, _, interface, error, _, host, port, txtLength, txt, context in
                    guard let context else { return }
                    let query = Unmanaged<DNSQuery<Service>>.fromOpaque(context).takeUnretainedValue()
                    guard error == kDNSServiceErr_NoError, let host else { return query.finish(.failure(DNSSDError(error))) }
                    let record = txt.map { Data(bytes: $0, count: Int(txtLength)) } ?? Data()
                    query.finish(.success(Service(
                        host: String(cString: host), port: UInt16(bigEndian: port),
                        txt: ScannerService.parseTXT(record), interface: interface
                    )))
                }, context)
            }
        }
    }

    /// The first routable IPv4 address of `host` as text ("192.168.1.20").
    static func ipv4Address(of host: String, interface: UInt32, timeout: Duration) async throws -> String {
        try await withTimeout(timeout) {
            try await DNSQuery<String>().run { context, ref in
                DNSServiceGetAddrInfo(
                    &ref, 0, interface, DNSServiceProtocol(kDNSServiceProtocol_IPv4), host,
                    { _, flags, _, error, _, address, _, context in
                        guard let context else { return }
                        let query = Unmanaged<DNSQuery<String>>.fromOpaque(context).takeUnretainedValue()
                        guard error == kDNSServiceErr_NoError else { return query.finish(.failure(DNSSDError(error))) }
                        guard flags & DNSServiceFlags(kDNSServiceFlagsAdd) != 0, let address,
                              address.pointee.sa_family == sa_family_t(AF_INET) else { return }
                        var text = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                        let converted = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { pointer in
                            var inAddress = pointer.pointee.sin_addr
                            return inet_ntop(AF_INET, &inAddress, &text, socklen_t(INET_ADDRSTRLEN)) != nil
                        }
                        guard converted else { return }
                        let bytes = text.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
                        // A self-assigned 169.254 address can come first but is not reachable from the
                        // router's network (seen with the OfficeJet 5200); wait for the real one.
                        guard let ipv4 = String(bytes: bytes, encoding: .ascii), !ipv4.hasPrefix("169.254.") else { return }
                        query.finish(.success(ipv4))
                    },
                    context
                )
            }
        }
    }

    /// Runs `operation`, failing with `URLError(.timedOut)` after `timeout`; cancelling the caller cancels both.
    private static func withTimeout<T: Sendable>(
        _ timeout: Duration, _ operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw URLError(.timedOut)
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { throw CancellationError() }
            return first
        }
    }
}

/// A dns_sd error code; "policy denied" means the Local Network permission is missing.
struct DNSSDError: LocalizedError {
    let code: DNSServiceErrorType

    init(_ code: DNSServiceErrorType) {
        self.code = code
    }

    var errorDescription: String? {
        code == DNSServiceErrorType(kDNSServiceErr_PolicyDenied)
            ? ScannerDiscovery.permissionMessage
            : URLError(.cannotFindHost).localizedDescription
    }
}

/// One dns_sd operation driven on its own serial queue. All state is touched only on `queue`; the C callback
/// finds this object through the context pointer, which stays valid until `finish` deallocates the service.
private final class DNSQuery<Value: Sendable>: @unchecked Sendable {
    private let queue = DispatchQueue(label: "\(AppIdentity.prefix).dnssd")
    private var ref: DNSServiceRef?
    private var continuation: CheckedContinuation<Value, any Error>?
    private var isFinished = false

    func run(
        _ start: @escaping @Sendable (UnsafeMutableRawPointer, inout DNSServiceRef?) -> DNSServiceErrorType
    ) async throws -> Value {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                queue.async {
                    guard !self.isFinished else { return continuation.resume(throwing: CancellationError()) }
                    self.continuation = continuation
                    var ref: DNSServiceRef?
                    let error = start(Unmanaged.passUnretained(self).toOpaque(), &ref)
                    guard error == kDNSServiceErr_NoError, let ref else { return self.finish(.failure(DNSSDError(error))) }
                    self.ref = ref
                    DNSServiceSetDispatchQueue(ref, self.queue)
                }
            }
        } onCancel: {
            queue.async { self.finish(.failure(CancellationError())) }
        }
    }

    /// Called on `queue` (from the callback or on cancellation); the first result wins.
    func finish(_ result: Result<Value, any Error>) {
        guard !isFinished else { return }
        isFinished = true
        if let ref { DNSServiceRefDeallocate(ref) }
        ref = nil
        continuation?.resume(with: result)
        continuation = nil
    }
}
