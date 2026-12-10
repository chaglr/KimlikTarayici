import Foundation

/// Attribute values from an IPP response. Integers and enums are `.integer`; keyword, name, text, uri,
/// charset, natural-language and MIME values are `.string`.
public enum IPPValue: Sendable, Equatable {
    case integer(Int)
    case boolean(Bool)
    case string(String)
}

/// Attributes of all groups of an IPP response, by name; 1setOf values keep their order.
public struct IPPAttributes: Sendable, Equatable {
    public private(set) var values: [String: [IPPValue]] = [:]

    public init(values: [String: [IPPValue]] = [:]) {
        self.values = values
    }

    public func strings(_ name: String) -> [String] {
        values[name, default: []].compactMap { if case .string(let text) = $0 { text } else { nil } }
    }

    public func integers(_ name: String) -> [Int] {
        values[name, default: []].compactMap { if case .integer(let number) = $0 { number } else { nil } }
    }

    mutating func append(_ value: IPPValue, to name: String) {
        values[name, default: []].append(value)
    }
}

/// Minimal IPP/1.1 encoding and decoding for Get-Printer-Attributes (RFC 8010).
public enum IPPMessage {
    enum Tag {
        static let operationAttributes: UInt8 = 0x01
        static let endOfAttributes: UInt8 = 0x03
        static let integer: UInt8 = 0x21
        static let boolean: UInt8 = 0x22
        static let enumValue: UInt8 = 0x23
        static let textWithLanguage: UInt8 = 0x35
        static let nameWithLanguage: UInt8 = 0x36
        static let textWithoutLanguage: UInt8 = 0x41
        static let nameWithoutLanguage: UInt8 = 0x42
        static let keyword: UInt8 = 0x44
        static let uri: UInt8 = 0x45
        static let charset: UInt8 = 0x47
        static let naturalLanguage: UInt8 = 0x48
        static let mimeMediaType: UInt8 = 0x49
    }

    static let getPrinterAttributes: UInt16 = 0x000B
    static let requestedAttributes = [
        "printer-state", "printer-state-reasons", "marker-names", "marker-levels", "marker-colors",
        "marker-types", "printer-make-and-model"
    ]

    /// Get-Printer-Attributes request body, version 1.1.
    public static func getPrinterAttributesRequest(printerURI: String, requestID: UInt32 = 1) -> Data {
        var data = Data([0x01, 0x01])
        data.appendUInt16(getPrinterAttributes)
        data.appendUInt32(requestID)
        data.append(Tag.operationAttributes)
        data.appendAttribute(tag: Tag.charset, name: "attributes-charset", value: "utf-8")
        data.appendAttribute(tag: Tag.naturalLanguage, name: "attributes-natural-language", value: "en")
        data.appendAttribute(tag: Tag.uri, name: "printer-uri", value: printerURI)
        for (index, keyword) in requestedAttributes.enumerated() {
            // Additional values of a 1setOf have an empty name.
            data.appendAttribute(tag: Tag.keyword, name: index == 0 ? "requested-attributes" : "", value: keyword)
        }
        data.append(Tag.endOfAttributes)
        return data
    }

    /// Decodes a response. Nil for malformed or truncated input, a version other than 1.x/2.x,
    /// or a status outside the successful range. Never traps.
    public static func decodeResponse(_ data: Data) -> IPPAttributes? {
        var reader = ByteReader(bytes: [UInt8](data))
        guard let major = reader.uint8(), (1...2).contains(major), reader.uint8() != nil,
              let status = reader.uint16(), status < 0x0100, reader.uint32() != nil else { return nil }
        var attributes = IPPAttributes()
        var lastName: String?
        while let tag = reader.uint8() {
            if tag == Tag.endOfAttributes { return attributes }
            if tag < 0x10 {
                // Group delimiter: printer, job, unsupported… attributes all go into one table.
                lastName = nil
                continue
            }
            guard let nameLength = reader.uint16(), let nameBytes = reader.bytes(Int(nameLength)),
                  let valueLength = reader.uint16(), let value = reader.bytes(Int(valueLength)) else { return nil }
            let name: String
            if nameBytes.isEmpty {
                guard let previous = lastName else { return nil }
                name = previous
            } else {
                name = utf8(nameBytes)
                lastName = name
            }
            if let decoded = decodeValue(tag: tag, value) { attributes.append(decoded, to: name) }
        }
        return nil
    }

    /// Invalid UTF-8 becomes an empty string.
    static func utf8(_ bytes: ArraySlice<UInt8>) -> String {
        String(bytes: bytes, encoding: .utf8) ?? ""
    }

    /// Unknown, out-of-band and badly sized values are skipped.
    static func decodeValue(tag: UInt8, _ value: ArraySlice<UInt8>) -> IPPValue? {
        switch tag {
        case Tag.integer, Tag.enumValue:
            guard value.count == 4 else { return nil }
            let raw = value.reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
            return .integer(Int(Int32(bitPattern: raw)))
        case Tag.boolean:
            guard value.count == 1, let byte = value.first else { return nil }
            return .boolean(byte != 0)
        case Tag.textWithoutLanguage, Tag.nameWithoutLanguage, Tag.keyword, Tag.uri, Tag.charset,
             Tag.naturalLanguage, Tag.mimeMediaType:
            return .string(utf8(value))
        case Tag.textWithLanguage, Tag.nameWithLanguage:
            // natural-language length and value, then text length and value.
            var reader = ByteReader(bytes: Array(value))
            guard let languageLength = reader.uint16(), reader.bytes(Int(languageLength)) != nil,
                  let textLength = reader.uint16(), let text = reader.bytes(Int(textLength)), reader.isAtEnd else { return nil }
            return .string(utf8(text))
        default:
            return nil
        }
    }
}

/// Bounds-checked big-endian reader.
struct ByteReader {
    let bytes: [UInt8]
    private(set) var offset = 0

    init(bytes: [UInt8]) {
        self.bytes = bytes
    }

    var isAtEnd: Bool { offset >= bytes.count }

    mutating func bytes(_ count: Int) -> ArraySlice<UInt8>? {
        guard count >= 0, count <= bytes.count - offset else { return nil }
        defer { offset += count }
        return bytes[offset..<offset + count]
    }

    mutating func uint8() -> UInt8? { bytes(1)?.first }

    mutating func uint16() -> UInt16? {
        bytes(2).map { $0.reduce(UInt16(0)) { $0 << 8 | UInt16($1) } }
    }

    mutating func uint32() -> UInt32? {
        bytes(4).map { $0.reduce(UInt32(0)) { $0 << 8 | UInt32($1) } }
    }
}

private extension Data {
    mutating func appendUInt16(_ value: UInt16) {
        append(contentsOf: [UInt8(value >> 8), UInt8(value & 0xFF)])
    }

    mutating func appendUInt32(_ value: UInt32) {
        append(contentsOf: [UInt8(value >> 24), UInt8(value >> 16 & 0xFF), UInt8(value >> 8 & 0xFF), UInt8(value & 0xFF)])
    }

    mutating func appendAttribute(tag: UInt8, name: String, value: String) {
        let nameBytes = Array(name.utf8.prefix(Int(UInt16.max)))
        let valueBytes = Array(value.utf8.prefix(Int(UInt16.max)))
        append(tag)
        appendUInt16(UInt16(nameBytes.count))
        append(contentsOf: nameBytes)
        appendUInt16(UInt16(valueBytes.count))
        append(contentsOf: valueBytes)
    }
}

/// Read-only IPP client: only Get-Printer-Attributes, over plain HTTP POST.
public struct IPPClient: Sendable {
    static let timeout: TimeInterval = 3
    static let maxResponseBytes = 1_000_000
    /// 631 is the IPP port; HP printers also answer on 80.
    static let ports = [631, 80]
    static let defaultPaths = ["/ipp/print", "/ipp"]

    private let host: String
    private let resourcePath: String?
    private let session: URLSession
    private static let sharedSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout
        return URLSession(configuration: configuration)
    }()

    /// `host` as in a URL (percent-encoded IPv6 zone allowed); `resourcePath` is the `_ipp._tcp` TXT `rp` when known.
    public init(host: String, resourcePath: String? = nil) {
        self.init(host: host, resourcePath: resourcePath, session: Self.sharedSession)
    }

    /// Test seam: a URLProtocol-backed session.
    init(host: String, resourcePath: String?, session: URLSession) {
        self.host = host
        self.resourcePath = resourcePath
        self.session = session
    }

    /// Resource paths to try, in order: the advertised `rp`, else `/ipp/print` then `/ipp`.
    static func paths(resourcePath: String?) -> [String] {
        guard let path = resourcePath?.trimmingCharacters(in: CharacterSet(charactersIn: "/ ")), !path.isEmpty else {
            return defaultPaths
        }
        return ["/" + path]
    }

    /// "fe80::1%25en0" → "[fe80::1%25en0]".
    static func urlHost(_ host: String) -> String {
        host.contains(":") && !host.hasPrefix("[") ? "[\(host)]" : host
    }

    public func fetch() async -> PrinterDetails? {
        let host = Self.urlHost(host)
        ports: for port in Self.ports {
            for path in Self.paths(resourcePath: resourcePath) {
                guard !Task.isCancelled,
                      let url = URL(string: "http://\(host):\(port)\(path)") else { return nil }
                switch await attributes(url: url, printerURI: "ipp://\(host):\(port)\(path)") {
                case .attributes(let attributes): return PrinterDetails(ipp: attributes)
                case .wrongPath: continue
                case .unreachable: continue ports
                }
            }
        }
        return nil
    }

    enum Outcome {
        case attributes(IPPAttributes)
        /// The port answers, but not with IPP on this path.
        case wrongPath
        /// Nothing answers on this port.
        case unreachable
    }

    func attributes(url: URL, printerURI: String) async -> Outcome {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = Self.timeout
        request.setValue("application/ipp", forHTTPHeaderField: "Content-Type")
        request.httpBody = IPPMessage.getPrinterAttributesRequest(printerURI: printerURI)
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  http.expectedContentLength <= Int64(Self.maxResponseBytes) else { return .wrongPath }
            var data = Data()
            for try await byte in bytes {
                guard data.count < Self.maxResponseBytes else { return .wrongPath }
                data.append(byte)
            }
            return IPPMessage.decodeResponse(data).map(Outcome.attributes) ?? .wrongPath
        } catch {
            return .unreachable
        }
    }
}
