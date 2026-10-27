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
    /// Words that mark a name as German even when it only has ü or ö (compared after simple folding).
    private static let germanHints = [
        "fuhrerschein", "fuhrungszeugnis", "ausweis", "aufenthalt", "gesundheit", "schwerbehind", "reisepass",
        "geburtsurkunde", "personal"
    ]

    /// ASCII for file names. German names (ß, ä, or a known German document word) become ae/oe/ue/ss;
    /// all others fold simply (dotless i, s-cedilla, g-breve, c-cedilla, o and u with umlaut become plain letters).
    public static func from(_ text: String) -> String {
        let simple = simpleFold(text)
        let isGerman = text.contains { "ßäÄ".contains($0) }
            || germanHints.contains { simple.lowercased().contains($0) }
        guard isGerman else { return simple }
        let german: [Character: String] = ["ä": "ae", "ö": "oe", "ü": "ue", "Ä": "Ae", "Ö": "Oe", "Ü": "Ue", "ß": "ss"]
        let replaced = text.map { german[$0] ?? String($0) }.joined()
        return simpleFold(replaced)
    }

    private static func simpleFold(_ text: String) -> String {
        let turkish: [Character: Character] = ["\u{131}": "i", "\u{130}": "I"]
        let mapped = String(text.map { turkish[$0] ?? $0 })
        let folded = mapped.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US"))
        return String(folded.unicodeScalars.filter(\.isASCII).map(Character.init))
    }

    /// `["Personalausweis", "Führerschein"]` → `Personalausweis_Fuehrerschein`.
    public static func fileName(for names: [String]) -> String {
        let parts = names
            .map { from($0).components(separatedBy: CharacterSet.alphanumerics.inverted).joined(separator: "-") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "-")) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "Documents" : parts.joined(separator: "_")
    }
}
