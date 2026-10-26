import Foundation

/// Pure helpers for AirScan (eSCL) Bonjour services: TXT records, the eSCL root URL and matching a
/// remembered scanner against the ones currently announced. No networking.
public enum ScannerService {
    /// Parses a DNS TXT record (length-prefixed `key=value` strings). Keys are lowercased; a key without
    /// `=` gets an empty value; the first occurrence of a key wins.
    public static func parseTXT(_ data: Data) -> [String: String] {
        var result: [String: String] = [:]
        var index = data.startIndex
        while index < data.endIndex {
            let length = Int(data[index])
            let start = data.index(after: index)
            let end = data.index(start, offsetBy: length, limitedBy: data.endIndex) ?? data.endIndex
            if let entry = String(bytes: data[start..<end], encoding: .utf8), !entry.isEmpty {
                let parts = entry.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                let key = parts[0].lowercased()
                if !key.isEmpty, result[key] == nil { result[key] = parts.count > 1 ? String(parts[1]) : "" }
            }
            index = end
        }
        return result
    }

    /// The eSCL resource path from the TXT record (`rs`), without slashes; `eSCL` when missing.
    public static func resourcePath(txt: [String: String]) -> String {
        let value = txt.first { $0.key.lowercased() == "rs" }?.value ?? ""
        // The device sends this text: keep plain path segments only, no query, fragment or parent references.
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._/"))
        let cleaned = String(String.UnicodeScalarView(value.unicodeScalars.filter { allowed.contains($0) }))
        let segments = cleaned.split(separator: "/").filter { $0 != "." && $0 != ".." }
        return segments.isEmpty ? "eSCL" : segments.joined(separator: "/")
    }

    /// A stable id for the scanner: the TXT `UUID` (lowercased) when announced, otherwise the service name.
    /// Instance names can change (HP appends a suffix such as "[7F5AB4]"), the UUID does not.
    public static func identifier(txt: [String: String], name: String) -> String {
        let uuid = txt.first { $0.key.lowercased() == "uuid" }?.value.trimmingCharacters(in: .whitespaces) ?? ""
        return uuid.isEmpty ? name : uuid.lowercased()
    }

    /// `http(s)://host:port/rs`, using HTTPS for `_uscans._tcp`. `host` may be a DNS-SD host target with a trailing dot ("HP….local."), an
    /// IPv4 address or an IPv6 address (bracketed here; a zone such as `%en0` is dropped).
    public static func baseURL(host: String, port: UInt16, resourcePath: String, serviceType: String = "_uscan._tcp") -> URL? {
        var host = host.hasSuffix(".") ? String(host.dropLast()) : host
        guard !host.isEmpty, port > 0 else { return nil }
        if host.contains(":") {
            host = "[" + (host.split(separator: "%").first.map(String.init) ?? host) + "]"
        }
        let path = resourcePath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let scheme = serviceType.trimmingCharacters(in: CharacterSet(charactersIn: ".")) == "_uscans._tcp" ? "https" : "http"
        return URL(string: "\(scheme)://\(host):\(port)/\(path)")
    }

    /// Base URL for an address typed by the user: `192.168.0.10`, `host:8080`, `[fe80::1]`, or a full
    /// http(s) URL. Defaults to port 8080 for bare addresses, strips trailing slashes and adds `/eSCL` once.
    public static func manualBaseURL(_ text: String) -> URL? {
        var input = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !input.isEmpty else { return nil }
        let hasScheme = input.contains("://")
        if !hasScheme { input = "http://" + input }
        guard var parts = URLComponents(string: input), let scheme = parts.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parts.host, !host.isEmpty, parts.user == nil
        else { return nil }
        parts.scheme = scheme
        if parts.port == nil, !hasScheme { parts.port = 8080 }
        var segments = parts.path.split(separator: "/").map(String.init)
        if !segments.contains(where: { $0.lowercased() == "escl" }) { segments.append("eSCL") }
        parts.path = "/" + segments.joined(separator: "/")
        parts.query = nil
        parts.fragment = nil
        return parts.url
    }

    /// The addresses to try for what the user typed. With a scheme or a port it is that one address. A bare host
    /// gets the usual eSCL ports in turn: 80 (most brands), 443 over HTTPS, then 8080 (HP).
    public static func manualCandidates(_ text: String) -> [URL] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let typed = manualBaseURL(trimmed) else { return [] }
        let hasPort = URLComponents(string: "http://" + trimmed)?.port != nil
        guard !trimmed.contains("://"), !hasPort else { return [typed] }
        return ["http://" + trimmed, "https://" + trimmed].compactMap(manualBaseURL) + [typed]
    }

    /// The name without a bracketed suffix or a Bonjour rename number: "HP OfficeJet Pro 8020 [7F5AB4]" and
    /// "Canon MF650C (2)" → "HP OfficeJet Pro 8020", "Canon MF650C".
    public static func baseName(_ name: String) -> String {
        var base = (name.components(separatedBy: " [").first ?? name).trimmingCharacters(in: .whitespaces)
        if let range = base.range(of: #" \(\d+\)$"#, options: .regularExpression) { base.removeSubrange(range) }
        return base
    }

    /// The candidate that a remembered selection (an id, or an older name-based id) refers to: same id,
    /// then same name, then same name without the bracketed suffix, but only when that names exactly one
    /// printer: two of the same model must not be swapped for each other.
    public static func match(stored: String, in candidates: [(id: String, name: String)]) -> String? {
        if let exact = candidates.first(where: { $0.id == stored || $0.id == stored.lowercased() }) { return exact.id }
        if let named = candidates.first(where: { $0.name == stored }) { return named.id }
        let base = baseName(stored)
        let sameModel = candidates.filter { baseName($0.name) == base }
        return sameModel.count == 1 ? sameModel[0].id : nil
    }
}
