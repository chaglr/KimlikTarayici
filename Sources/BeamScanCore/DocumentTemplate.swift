import Foundation

/// A kind of document the user can pick ("template"). Names are in the document country's own words, folded to
/// plain ASCII so they are safe in file names everywhere.
public struct DocumentTemplate: Codable, Hashable, Identifiable, Sendable {
    /// What the document is, whatever the country calls it. Optional so templates saved before it still decode.
    public enum Kind: String, Codable, Sendable {
        case idCard, passport, drivingLicence, residencePermit, healthCard, disabilityCard, other
    }

    public let name: String
    /// A passport data page, for example, has no back side to scan.
    public let hasBack: Bool
    public let kind: Kind?

    public var id: String { name }

    public init(name: String, hasBack: Bool = true, kind: Kind? = nil) {
        self.name = ASCIIName.from(name).trimmingCharacters(in: .whitespacesAndNewlines)
        self.hasBack = hasBack
        self.kind = kind
    }

    private init(_ name: String, _ kind: Kind) {
        self.init(name: name, hasBack: kind != .passport, kind: kind)
    }

    /// Countries with their own set, for the document country picker; any other region gets the generic set.
    public static let supportedRegions = ["DE", "AT", "CH", "TR", "FR", "ES", "IT", "NL", "PL", "GB", "US"]

    /// The built-in templates of one country (ISO region code such as "DE"), in that country's own words.
    public static func builtIn(for region: String) -> [DocumentTemplate] {
        switch region.uppercased() {
        case "DE":
            [.init("Personalausweis", .idCard), .init("Reisepass", .passport), .init("F\u{FC}hrerschein", .drivingLicence),
             .init("Aufenthaltstitel", .residencePermit), .init("Gesundheitskarte", .healthCard),
             .init("Schwerbehindertenausweis", .disabilityCard)]
        case "AT":
            [.init("Personalausweis", .idCard), .init("Reisepass", .passport), .init("F\u{FC}hrerschein", .drivingLicence),
             .init("Aufenthaltstitel", .residencePermit), .init("e-card", .healthCard),
             .init("Behindertenpass", .disabilityCard)]
        case "CH":
            [.init("Identit\u{E4}tskarte", .idCard), .init("Pass", .passport), .init("F\u{FC}hrerausweis", .drivingLicence),
             .init("Ausl\u{E4}nderausweis", .residencePermit), .init("Versichertenkarte", .healthCard)]
        case "TR":
            [.init("Kimlik Kart\u{131}", .idCard), .init("Pasaport", .passport), .init("Ehliyet", .drivingLicence),
             .init("\u{130}kamet \u{130}zni", .residencePermit)]
        case "FR":
            [.init("Carte d'identit\u{E9}", .idCard), .init("Passeport", .passport),
             .init("Permis de conduire", .drivingLicence), .init("Titre de s\u{E9}jour", .residencePermit),
             .init("Carte Vitale", .healthCard)]
        case "ES":
            [.init("DNI", .idCard), .init("Pasaporte", .passport), .init("Permiso de conducir", .drivingLicence),
             .init("TIE", .residencePermit), .init("Tarjeta sanitaria", .healthCard)]
        case "IT":
            [.init("Carta d'identit\u{E0}", .idCard), .init("Passaporto", .passport), .init("Patente", .drivingLicence),
             .init("Permesso di soggiorno", .residencePermit), .init("Tessera sanitaria", .healthCard)]
        case "NL":
            [.init("Identiteitskaart", .idCard), .init("Paspoort", .passport), .init("Rijbewijs", .drivingLicence),
             .init("Verblijfsdocument", .residencePermit), .init("Zorgpas", .healthCard)]
        case "PL":
            [.init("Dow\u{F3}d osobisty", .idCard), .init("Paszport", .passport), .init("Prawo jazdy", .drivingLicence),
             .init("Karta pobytu", .residencePermit), .init("Karta EKUZ", .healthCard)]
        default:
            [.init("ID Card", .idCard), .init("Passport", .passport),
             .init(region.uppercased() == "GB" ? "Driving Licence" : "Driver's License", .drivingLicence),
             .init("Residence Permit", .residencePermit), .init("Health Card", .healthCard)]
        }
    }
}

public enum ASCIIName {
    /// Words that mark a name as German even when it only has ü or ö (compared after simple folding).
    private static let germanHints = [
        "fuhrerschein", "fuhrungszeugnis", "ausweis", "aufenthalt", "gesundheit", "schwerbehind", "reisepass",
        "geburtsurkunde", "personal"
    ]

    /// ASCII for file names. German names (ß, ä, or a known German document word) become ae/oe/ue/ss;
    /// all others fold simply (accents drop; dotless i, l with stroke and the ligatures become plain letters).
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
        // Letters that are not a base letter plus a diacritic: Turkish dotless and dotted i, Polish l with stroke,
        // ligatures and o with stroke.
        let separate: [Character: String] = [
            "\u{131}": "i", "\u{130}": "I", "\u{142}": "l", "\u{141}": "L", "\u{153}": "oe", "\u{152}": "OE",
            "\u{E6}": "ae", "\u{C6}": "AE", "\u{F8}": "o", "\u{D8}": "O"
        ]
        let mapped = text.map { separate[$0] ?? String($0) }.joined()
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
