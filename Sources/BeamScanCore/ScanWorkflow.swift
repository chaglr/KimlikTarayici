import Foundation

/// The guided scanning order: each card's front, then its back, then the next card.
public enum ScanOrder {
    /// The first missing side. `cards[i][j]` tells whether side `j` (0 front, 1 back) of card `i` is scanned;
    /// a card without a back has one entry. Returns nil when everything is scanned.
    public static func nextMissing(_ cards: [[Bool]]) -> (card: Int, side: Int)? {
        for (card, sides) in cards.enumerated() {
            if let side = sides.firstIndex(of: false) { return (card, side) }
        }
        return nil
    }
}

/// Pairing the backs of a batch with its fronts: by position on the glass, which the user keeps by turning
/// the cards over in place.
public enum BatchPairing {
    public struct Result<Back> {
        /// One entry per front: its back, or nil when there are fewer backs than fronts.
        public let backs: [Back?]
        /// Number of backs found when it differs from the number of fronts; nil when they match.
        public let mismatch: Int?
        /// Fronts that received a back.
        public var pairedCount: Int { backs.compactMap(\.self).count }
    }

    public static func pair<Back>(fronts: Int, backs: [Back]) -> Result<Back> {
        Result(
            backs: (0..<fronts).map { $0 < backs.count ? backs[$0] : nil },
            mismatch: backs.count == fronts ? nil : backs.count
        )
    }
}

/// File names for one PDF per card.
public enum FileNaming {
    /// `Yilmaz_Ayse_2026-10-27_Surucu-Belgesi`: surname, given name, date and document type, in ASCII. Empty
    /// parts are left out, so the date alone is a valid name.
    public static func personal(surname: String, givenName: String, date: Date, documentType: String) -> String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return ASCIIName.fileName(for: [surname, givenName, day, documentType])
    }

    /// `Personalausweis`, `Personalausweis_2`, …: unique among themselves (ignoring case) and never one for
    /// which `exists` (e.g. a file already in the folder) returns true.
    public static func uniqueNames(for bases: [String], exists: (String) -> Bool = { _ in false }) -> [String] {
        var used: Set<String> = []
        return bases.map { base in
            var name = base, counter = 1
            while used.contains(name.lowercased()) || exists(name) {
                counter += 1
                name = "\(base)_\(counter)"
            }
            used.insert(name.lowercased())
            return name
        }
    }

    /// The name a save again gets in the folder of the last save: the last name while it is free, else the next
    /// number (`_2`, `_3`, …), never one for which `exists` returns true. A last name that already ends in a number
    /// counts on from it, so `Scan_2` is followed by `Scan_3`, not `Scan_2_2`.
    public static func nameForSavingAgain(_ lastName: String, exists: (String) -> Bool) -> String {
        var base = lastName, counter = 1
        if let underscore = lastName.lastIndex(of: "_") {
            let digits = lastName[lastName.index(after: underscore)...]
            // Capped so a typed name like `Scan_9223372036854775807` cannot overflow the counter.
            if let number = Int(digits), number > 1, number < 1_000_000, String(number) == digits {
                base = String(lastName[..<underscore])
                counter = number
            }
        }
        var name = lastName
        while exists(name) {
            counter += 1
            name = "\(base)_\(counter)"
        }
        return name
    }
}
