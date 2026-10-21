import Foundation

/// Persisted address and identity. JSON preserves tabs and other characters in device names;
/// older installations stored just `id<TAB>url`.
public struct RememberedScanner: Codable, Equatable, Sendable {
    public let id: String
    public let url: URL
    public let uuid: String?
    public let makeAndModel: String?

    public init(id: String, url: URL, capabilities: ScannerCapabilities? = nil) {
        self.id = id
        self.url = url
        uuid = Self.normalizedUUID(capabilities?.uuid) ?? Self.normalizedUUID(id)
        makeAndModel = Self.normalizedModel(capabilities?.makeAndModel)
    }

    public init?(stored: String) {
        if let decoded = try? JSONDecoder().decode(Self.self, from: Data(stored.utf8)) {
            self = decoded
        } else {
            let parts = stored.split(separator: "\t", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty, let url = URL(string: String(parts[1])) else { return nil }
            self.init(id: String(parts[0]), url: url)
        }
        guard ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              let host = url.host, !host.isEmpty else { return nil }
    }

    public var stored: String? {
        (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// Every identity field saved for this scanner must be reported again and equal; at least one must be saved.
    /// A saved UUID that the scanner stops reporting is a mismatch, not a reason to fall back to the model alone.
    public func matches(_ capabilities: ScannerCapabilities) -> Bool {
        let saved = [
            (uuid, Self.normalizedUUID(capabilities.uuid)),
            (makeAndModel, Self.normalizedModel(capabilities.makeAndModel))
        ].compactMap { saved, reported in saved.map { ($0, reported) } }
        return !saved.isEmpty && saved.allSatisfy { $0 == $1 && $1 != nil }
    }

    private static func normalizedUUID(_ text: String?) -> String? {
        guard var text = text?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if text.hasPrefix("urn:uuid:") { text = String(text.dropFirst(9)) }
        return UUID(uuidString: text)?.uuidString.lowercased()
    }

    private static func normalizedModel(_ text: String?) -> String? {
        let value = text?.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ").lowercased()
        return value.flatMap { $0.isEmpty ? nil : $0 }
    }
}
