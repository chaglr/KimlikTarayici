import Foundation
import FoundationModels
import Vision
import Synchronization

@Generable
public enum DocumentType: String, Sendable, CaseIterable {
    case passport, idCard, drivingLicence, residencePermit, other

    public var title: String {
        switch self {
        case .passport: loc("Passport")
        case .idCard: loc("ID card")
        case .drivingLicence: loc("Driving licence")
        case .residencePermit: loc("Residence permit")
        case .other: loc("Other document")
        }
    }

    public static func mrzCode(_ code: Character) -> Self? {
        switch code {
        case "P": .passport
        case "I", "A", "C": .idCard
        default: nil
        }
    }
}

public struct CardInfo: Sendable {
    public var docType: DocumentType
    public var country: String?
    public var localName: String?
    public var expiry: Date?

    public init(docType: DocumentType, country: String? = nil, localName: String? = nil, expiry: Date? = nil) {
        self.docType = docType
        self.country = country
        self.localName = localName
        self.expiry = expiry
    }

    public func fileName(scanDate: Date) -> String {
        let country = country == "DEU" ? "DE" : country
        let name = localName ?? (country == "DE" ? germanName : docType.rawValue)
        let date = scanDate.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return ASCIIName.fileName(for: [name]) + (country.map { "_" + ASCIIName.fileName(for: [$0]) } ?? "") + "_" + date
    }

    private var germanName: String {
        switch docType {
        case .passport: "Reisepass"
        case .idCard: "Personalausweis"
        case .drivingLicence: "Fuehrerschein"
        case .residencePermit: "Aufenthaltstitel"
        case .other: "Dokument"
        }
    }
}

/// MRZ fields only; holder names and document numbers are never retained.
public struct MRZResult: Sendable {
    public let info: CardInfo
    public let expiry: String
}

public enum MRZParser {
    public static func checkDigit(_ text: String) -> Int? {
        let weights = [7, 3, 1]
        var sum = 0
        for (index, scalar) in text.unicodeScalars.enumerated() {
            let value: Int
            switch scalar.value {
            case 48...57: value = Int(scalar.value - 48)
            case 65...90: value = Int(scalar.value - 65 + 10)
            case 60: value = 0
            default: return nil
            }
            sum += value * weights[index % 3]
        }
        return sum % 10
    }

    public static func parse(_ lines: [String]) -> MRZResult? {
        let lines = lines.map { $0.uppercased().filter { !$0.isWhitespace } }
        for index in lines.indices where index + 1 < lines.count {
            let first = Array(lines[index])
            let second = Array(lines[index + 1])
            guard let code = first.first, let type = DocumentType.mrzCode(code) else { continue }
            if first.count == 44, second.count == 44, code == "P" {
                let row = correctedNumber(
                    corrected(second, ranges: [9..<10, 13..<20, 21..<28, 42..<44]), field: 0..<9, digit: 9
                )
                guard valid(row, field: 0..<9, digit: 9), valid(row, field: 13..<19, digit: 19),
                      valid(row, field: 21..<27, digit: 27),
                      validOptionalNumber(row),
                      checkDigit(String(row[0..<10] + row[13..<20] + row[21..<43])) == row[43].wholeNumberValue
                else { continue }
                return result(first, type: type, expiry: String(row[21..<27]))
            }
            if first.count == 36, second.count == 36 {
                let row = correctedNumber(
                    corrected(second, ranges: [9..<10, 13..<20, 21..<28, 35..<36]), field: 0..<9, digit: 9
                )
                guard validNumber(row, at: 0, optional: 28..<35), valid(row, field: 13..<19, digit: 19),
                      valid(row, field: 21..<27, digit: 27),
                      checkDigit(String(row[0..<10] + row[13..<20] + row[21..<35])) == row[35].wholeNumberValue
                else { continue }
                return result(first, type: type, expiry: String(row[21..<27]))
            }
            if first.count == 30, second.count == 30, index + 2 < lines.count, lines[index + 2].count == 30 {
                let top = correctedNumber(corrected(first, ranges: [14..<15]), field: 5..<14, digit: 14)
                let row = corrected(second, ranges: [0..<7, 8..<15, 29..<30])
                guard validNumber(top, at: 5, optional: 15..<30), valid(row, field: 0..<6, digit: 6),
                      valid(row, field: 8..<14, digit: 14),
                      checkDigit(String(top[5..<30] + row[0..<7] + row[8..<15] + row[18..<29])) == row[29].wholeNumberValue
                else { continue }
                return result(top, type: type, expiry: String(row[8..<14]))
            }
        }
        return nil
    }

    /// TD1/TD2 document number starting at `start`: nine characters with a check digit, or (ICAO 9303-5/-6)
    /// a `<` in the check digit position with the rest of the number and its check digit at the start of
    /// the `optional` data.
    private static func validNumber(_ row: [Character], at start: Int, optional: Range<Int>) -> Bool {
        let digit = start + 9
        guard row[digit] == "<" else { return valid(row, field: start..<digit, digit: digit) }
        let rest = row[optional].prefix { $0 != "<" }
        guard rest.count >= 2, let check = rest.last?.wholeNumberValue else { return false }
        return checkDigit(String(row[start..<digit] + rest.dropLast())) == check
    }

    private static func validOptionalNumber(_ row: [Character]) -> Bool {
        if row[42] == "<" { return row[28..<42].allSatisfy { $0 == "<" } }
        return valid(row, field: 28..<42, digit: 42)
    }

    private static func corrected(_ row: [Character], ranges: [Range<Int>]) -> [Character] {
        var row = row
        for range in ranges {
            for index in range where row[index] == "O" { row[index] = "0" }
        }
        return row
    }

    /// Only correct an ambiguous document number if the original checksum fails.
    private static func correctedNumber(_ row: [Character], field: Range<Int>, digit: Int) -> [Character] {
        if valid(row, field: field, digit: digit) { return row }
        var candidates = [row]
        for index in field where row[index] == "O" || row[index] == "0" {
            candidates += candidates.map { candidate in
                var copy = candidate
                copy[index] = copy[index] == "O" ? "0" : "O"
                return copy
            }
        }
        return candidates.first { valid($0, field: field, digit: digit) } ?? row
    }

    private static func valid(_ row: [Character], field: Range<Int>, digit: Int) -> Bool {
        checkDigit(String(row[field])) == row[digit].wholeNumberValue
    }

    private static func result(_ row: [Character], type: DocumentType, expiry: String) -> MRZResult? {
        let country = String(row[2..<5]).replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: "0", with: "O")
        guard country == "D" || country.count == 3, country.allSatisfy({ $0.isASCII && $0.isLetter }),
              expiry.allSatisfy(\.isNumber),
              let month = Int(expiry.dropFirst(2).prefix(2)), (1...12).contains(month),
              let day = Int(expiry.suffix(2)), (1...31).contains(day) else { return nil }
        return MRZResult(info: CardInfo(docType: type, country: country == "D" || country == "DEU" ? "DE" : country,
                                             expiry: DocumentExpiry.parse(expiry)),
                         expiry: expiry)
    }
}

public enum DocumentRecognition {
    public static let maxPromptCharacters = 600
    public static let modelTimeout = Duration.seconds(4)

    public static func prompt(_ lines: [String]) -> String {
        let titles = lines.filter { line in
            line.contains(where: \.isLetter) && line.filter { $0 == "<" }.count * 3 < line.count
        }
        return String(titles.joined(separator: "\n").prefix(maxPromptCharacters))
    }

    /// Blocking Vision work: call only on ImageProcessor's dispatch queue.
    public static func readText(
        _ image: ScanImage, report: @escaping @Sendable (RecognitionTrace) -> Void = { _ in }
    ) throws -> [String] {
        var trace = RecognitionTrace()
        let start = ContinuousClock.now
        trace.record(.visionOCR, state: .running)
        report(trace)
        do {
            let lines = try recognizedLines(image, languageCorrection: false).map(\.text)
            trace.record(.visionOCR, state: .done, duration: start.duration(to: .now))
            report(trace)
            return lines
        } catch {
            trace.record(.visionOCR, state: .failed, duration: start.duration(to: .now))
            report(trace)
            throw error
        }
    }

    public struct TextLine: Sendable {
        public let text: String
        /// Normalized image coordinates, with a bottom-left origin.
        public let boundingBox: CGRect
    }

    /// Blocking Vision work: call only on ImageProcessor's dispatch queue.
    public static func recognizedLines(_ image: ScanImage, languageCorrection: Bool = true) throws -> [TextLine] {
        let pixels = image.pixelSize
        let working = image.scaled(by: min(1, 2000 / max(pixels.width, pixels.height, 1))) ?? image
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = languageCorrection
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: working.cgImage, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return TextLine(text: text, boundingBox: observation.boundingBox)
        }
    }

    public static func recognize(
        _ lines: [String], useModel: Bool = true,
        trace initialTrace: RecognitionTrace = RecognitionTrace(),
        report: @escaping @Sendable (RecognitionTrace) -> Void = { _ in },
        classifier: @escaping @Sendable (String) async -> CardInfo? = { await ModelWarmer.shared.classify($0) }
    ) async -> CardInfo? {
        var trace = initialTrace
        let clock = ContinuousClock()
        let mrzStart = clock.now
        trace.record(.mrzParse, state: .running)
        report(trace)
        let mrz = MRZParser.parse(lines)
        trace.record(.mrzParse, state: .done, duration: mrzStart.duration(to: clock.now))
        report(trace)
        if let mrz {
            let printed = heuristic(lines)
            let type: DocumentType = mrz.info.docType == .idCard && printed?.docType == .residencePermit
                ? .residencePermit : mrz.info.docType
            return CardInfo(docType: type, country: mrz.info.country,
                            localName: printed?.docType == type ? printed?.localName : nil, expiry: mrz.info.expiry)
        }
        let fallback = heuristic(lines)
        guard fallback == nil, useModel, !Task.isCancelled else { return fallback }
        let text = prompt(lines)
        guard !text.isEmpty else { return fallback }
        // Unstructured tasks let the deadline return even if the model ignores cancellation.
        let race = RecognitionRace()
        let modelStart = clock.now
        trace.record(.modelClassify, state: .running)
        report(trace)
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                race.install(continuation)
                let model = Task { race.finish(await classifier(text)) }
                let timer = Task {
                    try? await Task.sleep(for: modelTimeout)
                    race.finish(fallback)
                }
                race.add([model, timer])
            }
        } onCancel: { race.finish(nil) }
        let elapsed = modelStart.duration(to: clock.now)
        let outcome: RecognitionTrace.State = result != nil ? .done : elapsed >= modelTimeout ? .timedOut : .failed
        trace.record(.modelClassify, state: outcome, duration: elapsed)
        report(trace)
        return result
    }

    /// A title the model read from the card. Known titles win; other text is kept only when it looks like a
    /// title (short, no digits, no MRZ filler), so a model guess can still name the file.
    public static func modelTitle(_ text: String?) -> String? {
        guard let text else { return nil }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 60, !clean.contains(where: \.isNumber), !clean.contains("<") else {
            return nil
        }
        return heuristic([clean])?.localName ?? clean
    }

    public static func heuristic(_ lines: [String]) -> CardInfo? {
        for line in lines {
            if let match = knownTitle(line) { return CardInfo(docType: match.type, localName: match.title) }
        }
        return nil
    }

    private static func knownTitle(_ text: String) -> (type: DocumentType, title: String)? {
        let titles: [(DocumentType, String)] = [
            (.idCard, "Personalausweis"), (.idCard, "Identity card"), (.idCard, "Kimlik kart\u{131}"),
            (.passport, "Reisepass"), (.passport, "Passport"), (.passport, "Passeport"), (.passport, "Pasaport"),
            (.drivingLicence, "F\u{FC}hrerschein"), (.drivingLicence, "Driving licence"), (.drivingLicence, "Driver license"),
            (.residencePermit, "Aufenthaltstitel"), (.residencePermit, "Residence permit")
        ]
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en"))
        return titles.first { folded == $0.1.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                                    locale: Locale(identifier: "en")) }.map { ($0.0, $0.1) }
    }
}
