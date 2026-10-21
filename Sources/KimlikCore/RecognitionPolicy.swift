import Foundation

public struct RecognitionPolicy: Sendable, Hashable {
    public let recognizeDocuments: Bool
    public let useAppleIntelligence: Bool
    public let suggestFileNames: Bool
    public let autoSelectTemplate: Bool
    public let warnExpired: Bool

    public init(recognizeDocuments: Bool = true, useAppleIntelligence: Bool = true,
                suggestFileNames: Bool = true, autoSelectTemplate: Bool = true, warnExpired: Bool = true) {
        self.recognizeDocuments = recognizeDocuments
        self.useAppleIntelligence = recognizeDocuments && useAppleIntelligence
        self.suggestFileNames = recognizeDocuments && suggestFileNames
        self.autoSelectTemplate = recognizeDocuments && autoSelectTemplate
        self.warnExpired = recognizeDocuments && warnExpired
    }

    /// The template a recognised type suggests. Not one without a back when a back was scanned: the back would
    /// then be left out of the PDF.
    public static func suggestedTemplate(for info: CardInfo, hasScannedBack: Bool) -> DocumentTemplate? {
        guard let template = template(for: info.docType) else { return nil }
        return template.hasBack || !hasScannedBack ? template : nil
    }

    public static func template(for type: DocumentType) -> DocumentTemplate? {
        let index: Int
        switch type {
        case .idCard: index = 0
        case .passport: index = 1
        case .drivingLicence: index = 2
        case .residencePermit: index = 3
        case .other: return nil
        }
        return DocumentTemplate.builtIn[index]
    }
}

public enum DocumentExpiry {
    public static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    public static func parse(_ text: String) -> Date? {
        guard text.count == 6, text.allSatisfy({ $0.isASCII && $0.isNumber }),
              let year = Int(text.prefix(2)), let month = Int(text.dropFirst(2).prefix(2)),
              let day = Int(text.suffix(2)) else { return nil }
        let parts = DateComponents(year: 2000 + year, month: month, day: day)
        guard let date = calendar.date(from: parts),
              calendar.dateComponents([.year, .month, .day], from: date) == parts else { return nil }
        return date
    }

    public static func isExpired(_ expiry: Date?, today: Date = .now) -> Bool {
        guard let expiry else { return false }
        return expiry < calendar.startOfDay(for: today)
    }
}
