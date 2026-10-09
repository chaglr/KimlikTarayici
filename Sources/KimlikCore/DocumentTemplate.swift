import Foundation

/// A kind of document the user can pick ("template"); names are German in plain ASCII so they are
/// safe in file names everywhere.
public struct DocumentTemplate: Codable, Hashable, Identifiable, Sendable {
    public let name: String
    /// A passport data page, for example, has no back side to scan.
    public let hasBack: Bool

    public var id: String { name }

    public init(name: String, hasBack: Bool = true) {
        self.name = ASCIIName.from(name).trimmingCharacters(in: .whitespacesAndNewlines)
        self.hasBack = hasBack
    }

    public static let builtIn: [DocumentTemplate] = [
        DocumentTemplate(name: "Personalausweis"),
        DocumentTemplate(name: "Reisepass", hasBack: false),
        DocumentTemplate(name: "Fuehrerschein"),
        DocumentTemplate(name: "Aufenthaltstitel"),
        DocumentTemplate(name: "Gesundheitskarte"),
        DocumentTemplate(name: "Schwerbehindertenausweis")
    ]
}

public enum ASCIIName {
    /// German-aware transliteration (ü → ue, ß → ss), then any remaining accents removed.
    public static func from(_ text: String) -> String {
        let german: [Character: String] = ["ä": "ae", "ö": "oe", "ü": "ue", "Ä": "Ae", "Ö": "Oe", "Ü": "Ue", "ß": "ss"]
        let replaced = text.map { german[$0] ?? String($0) }.joined()
        let folded = replaced.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
        return String(folded.unicodeScalars.filter(\.isASCII).map(Character.init))
    }

    /// `["Personalausweis", "Führerschein"]` → `Personalausweis_Fuehrerschein`.
    public static func fileName(for names: [String]) -> String {
        let parts = names
            .map { from($0).components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "-") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-")) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "Dokumente" : parts.joined(separator: "_")
    }
}
