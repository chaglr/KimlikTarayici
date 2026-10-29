import Foundation

/// Titles of common cards, found in the card's text with a few OCR mistakes allowed. A match names the card at
/// once and spelt right (a misread "FUERBERSCHEIN" still reads as the driving licence); the on-device model is
/// asked only about other cards. The title printed first wins over the translations printed after it.
public enum KnownDocuments {
    /// Titles per country, so additions stay local.
    static let titlesByCountry: KeyValuePairs<String, [String]> = [
        "DE": [
            "Kinderreisepass", "Reisepass", "Personalausweis", "F\u{FC}hrerschein", "Aufenthaltstitel",
            "Aufenthaltserlaubnis", "Aufenthaltskarte", "Niederlassungserlaubnis", "Gesundheitskarte",
            "Europ\u{E4}ische Krankenversicherungskarte", "Schwerbehindertenausweis", "Dienstausweis", "BahnCard"
        ],
        "TR": ["Kimlik Kart\u{131}", "S\u{FC}r\u{FC}c\u{FC} Belgesi", "Pasaport", "Ikamet Izni"],
        "ES": [
            "Documento nacional de identidad", "Pasaporte", "Permiso de conducci\u{F3}n", "Permiso de residencia",
            "Tarjeta de identidad de extranjero", "Tarjeta sanitaria"
        ],
        "IT": [
            "Carta d'identit\u{E0}", "Passaporto", "Patente di guida", "Permesso di soggiorno", "Tessera sanitaria"
        ],
        "NL": ["Identiteitskaart", "Paspoort", "Rijbewijs", "Verblijfsdocument", "Zorgpas"],
        "PL": [
            "Dow\u{F3}d osobisty", "Paszport", "Prawo jazdy", "Karta pobytu",
            "Europejska Karta Ubezpieczenia Zdrowotnego"
        ],
        "FR": [
            "Carte nationale d'identit\u{E9}", "Carte d'identit\u{E9}", "Passeport", "Permis de conduire",
            "Titre de s\u{E9}jour", "Carte de s\u{E9}jour", "Carte Vitale"
        ],
        "GB/US": [
            "Student Identity Card", "Identity Card", "Passport", "Driving Licence", "Driver License",
            "Residence Permit", "Permanent Resident Card", "European Health Insurance Card"
        ]
    ]
    static let titles = titlesByCountry.flatMap(\.value)

    /// Big retail banks per country. A bank card has no title; the model picked a field label ("IBAN") or the
    /// brand both cards share ("Maestro"), so the bank's name tells such cards apart.
    static let banksByCountry: KeyValuePairs<String, [String]> = [
        "DE": [
            "Sparkasse", "Deutsche Bank", "Commerzbank", "Postbank", "ING", "DKB", "comdirect", "Volksbank",
            "Raiffeisenbank", "Targobank", "Santander", "HypoVereinsbank", "N26", "Consorsbank", "norisbank",
            "Sparda-Bank", "PSD Bank"
        ],
        "TR": [
            "Ziraat", "\u{130}\u{15F} Bankas\u{131}", "Garanti BBVA", "Akbank", "Yap\u{131} Kredi", "Halkbank",
            "Vak\u{131}fBank", "QNB", "DenizBank", "Enpara"
        ],
        "FR": [
            "BNP Paribas", "Cr\u{E9}dit Agricole", "Soci\u{E9}t\u{E9} G\u{E9}n\u{E9}rale", "Cr\u{E9}dit Mutuel",
            "La Banque Postale", "Caisse d'Epargne", "Banque Populaire", "LCL", "CIC", "Boursorama"
        ],
        "ES": ["BBVA", "CaixaBank", "Banco Sabadell", "Bankinter", "Unicaja", "Abanca", "Kutxabank"],
        "IT": [
            "Intesa Sanpaolo", "UniCredit", "Banco BPM", "BPER", "Monte dei Paschi", "BancoPosta", "Fineco", "Credem"
        ],
        "NL": ["ABN AMRO", "Rabobank", "SNS", "ASN Bank", "Triodos", "bunq", "Knab"],
        "PL": ["PKO BP", "Pekao", "mBank", "Millennium", "Alior", "Citi Handlowy", "VeloBank"],
        "GB": [
            "Barclays", "HSBC", "Lloyds", "NatWest", "Nationwide", "Halifax", "TSB", "Monzo", "Starling", "Revolut",
            "Metro Bank"
        ],
        "US": ["Chase", "Bank of America", "Wells Fargo", "Citi", "Capital One", "PNC", "Truist", "TD Bank"]
    ]
    static let banks = banksByCountry.flatMap(\.value)
    static let brands = [
        "girocard", "Maestro", "V PAY", "Mastercard", "Visa", "American Express", "Bancomat", "Troy"
    ]

    /// "Sparkasse girocard": the bank and the card brand printed on a payment card; nil when neither is found.
    public static func paymentCard(_ lines: [String]) -> String? {
        let found = [first(of: banks, in: lines), first(of: brands, in: lines)].compactMap(\.self)
        return found.isEmpty ? nil : found.joined(separator: " ")
    }

    /// The first known title printed in `lines`, allowing one wrong letter in six.
    public static func match(_ lines: [String]) -> String? {
        first(of: titles, in: lines)
    }

    private static func first(of titles: [String], in lines: [String]) -> String? {
        let lineWords = lines.map { $0.split { !$0.isLetter && !$0.isNumber }.map { fold(String($0)) } }
        let titleParts = titles.map { $0.split { !$0.isLetter && !$0.isNumber }.map { fold(String($0)) } }
        let exact = Set(titleParts.map { $0.joined() })
        // The title printed first wins ("PASSPORT PASSEPORT PASAPORTE" is a passport in English); list order
        // only breaks ties at one position ("Carte nationale d'identite" before "Carte d'identite").
        for words in lineWords {
            for start in words.indices {
                for (title, parts) in zip(titles, titleParts) where start + parts.count <= words.count {
                    let target = parts.joined()
                    let read = words[start..<start + parts.count].joined()
                    // A misread never takes text that is exactly another title: "PASAPORTE" is not "Pasaport".
                    if read == target || (!exact.contains(read) && distance(read, target) <= target.count / 6) {
                        return title
                    }
                }
            }
        }
        return nil
    }

    /// Lowercase letters without accents; the Turkish dotless i counts as i.
    static func fold(_ text: String) -> String {
        text.lowercased().replacingOccurrences(of: "\u{131}", with: "i")
            .folding(options: .diacriticInsensitive, locale: nil)
    }

    /// Levenshtein distance: letters to change, add or remove to turn `first` into `second`.
    static func distance(_ first: String, _ second: String) -> Int {
        let first = Array(first), second = Array(second)
        var previous = Array(0...second.count)
        for (row, letter) in first.enumerated() {
            var current = [row + 1]
            for (column, other) in second.enumerated() {
                current.append(min(previous[column + 1] + 1, current[column] + 1, previous[column] + (letter == other ? 0 : 1)))
            }
            previous = current
        }
        return previous[second.count]
    }
}
