import Foundation

/// Titles of common cards, found in the card's text with a few OCR mistakes allowed. A match names the card at
/// once and spelt right (a misread "FUERBERSCHEIN" still reads as the driving licence); the on-device model is
/// asked only about other cards. National titles come before the English ones printed beside them.
public enum KnownDocuments {
    static let titles = [
        // Germany
        "Kinderreisepass", "Reisepass", "Personalausweis", "F\u{FC}hrerschein", "Aufenthaltstitel",
        "Aufenthaltserlaubnis", "Aufenthaltskarte", "Niederlassungserlaubnis", "Gesundheitskarte",
        "Europ\u{E4}ische Krankenversicherungskarte", "Schwerbehindertenausweis", "Dienstausweis", "BahnCard",
        // Turkey
        "Kimlik Kart\u{131}", "S\u{FC}r\u{FC}c\u{FC} Belgesi", "Pasaport", "Ikamet Izni",
        // English, French, Italian, Spanish, Dutch
        "Identity Card", "Passport", "Driving Licence", "Driver License", "Residence Permit",
        "Student Identity Card", "Carte d'identit\u{E9}", "Passeport", "Permis de conduire",
        "Carta d'identit\u{E0}", "Patente di guida", "Documento nacional de identidad", "Rijbewijs",
        "Identiteitskaart"
    ]

    /// Banks whose cards are common in Germany and Turkey. A bank card has no title; the model picked a field
    /// label ("IBAN") or the brand both cards share ("Maestro"), so the bank's name tells such cards apart.
    static let banks = [
        "Sparkasse", "Deutsche Bank", "Commerzbank", "Postbank", "ING", "DKB", "comdirect", "Volksbank",
        "Raiffeisenbank", "Targobank", "Santander", "HypoVereinsbank", "N26", "Consorsbank", "norisbank",
        "Sparda-Bank", "PSD Bank", "Ziraat", "\u{130}\u{15F} Bankas\u{131}", "Garanti BBVA", "Akbank",
        "Yap\u{131} Kredi", "Halkbank", "Vak\u{131}fBank", "QNB", "DenizBank", "Enpara"
    ]
    static let brands = ["girocard", "Maestro", "V PAY", "Mastercard", "Visa", "Troy"]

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
        for title in titles {
            let parts = title.split { !$0.isLetter && !$0.isNumber }.map { fold(String($0)) }
            let target = parts.joined()
            let allowed = target.count / 6
            for words in lineWords where words.count >= parts.count {
                for start in 0...(words.count - parts.count)
                where distance(words[start..<start + parts.count].joined(), target) <= allowed {
                    return title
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
