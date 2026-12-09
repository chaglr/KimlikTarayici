import Foundation
import FoundationModels
import Vision
import Synchronization

/// What recognition learned about a card. Holder names and document numbers are never kept.
public struct CardInfo: Sendable {
    /// What the document is, in its own words ("Driving licence", "Health card"): from the on-device model, else
    /// from the MRZ, else typed by the user. Any kind of card, no fixed list.
    public var documentType: String?
    public var country: String?
    public var expiry: Date?
    /// False for a passport data page (MRZ), which has no back to scan; nil when unknown.
    public var hasBack: Bool?

    public init(documentType: String? = nil, country: String? = nil, expiry: Date? = nil, hasBack: Bool? = nil) {
        self.documentType = documentType
        self.country = country
        self.expiry = expiry
        self.hasBack = hasBack
    }

    /// `2026-10-27_Fuehrerschein`: the date and type parts of `Surname_Name_Date_Type`.
    public func fileName(scanDate: Date) -> String {
        let date = scanDate.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return ([date] + [documentType].compactMap(\.self).map { ASCIIName.fileName(for: [$0]) }).joined(separator: "_")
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
            guard let code = first.first, "PIAC".contains(code) else { continue }
            if first.count == 44, second.count == 44, code == "P" {
                let row = correctedNumber(
                    corrected(second, ranges: [9..<10, 13..<20, 21..<28, 42..<44]), field: 0..<9, digit: 9
                )
                guard valid(row, field: 0..<9, digit: 9), valid(row, field: 13..<19, digit: 19),
                      valid(row, field: 21..<27, digit: 27),
                      validOptionalNumber(row),
                      checkDigit(String(row[0..<10] + row[13..<20] + row[21..<43])) == row[43].wholeNumberValue
                else { continue }
                return result(first, code: code, expiry: String(row[21..<27]))
            }
            if first.count == 36, second.count == 36 {
                let row = correctedNumber(
                    corrected(second, ranges: [9..<10, 13..<20, 21..<28, 35..<36]), field: 0..<9, digit: 9
                )
                guard validNumber(row, at: 0, optional: 28..<35), valid(row, field: 13..<19, digit: 19),
                      valid(row, field: 21..<27, digit: 27),
                      checkDigit(String(row[0..<10] + row[13..<20] + row[21..<35])) == row[35].wholeNumberValue
                else { continue }
                return result(first, code: code, expiry: String(row[21..<27]))
            }
            if first.count == 30, second.count == 30, index + 2 < lines.count, lines[index + 2].count == 30 {
                let top = correctedNumber(corrected(first, ranges: [14..<15]), field: 5..<14, digit: 14)
                let row = corrected(second, ranges: [0..<7, 8..<15, 29..<30])
                guard validNumber(top, at: 5, optional: 15..<30), valid(row, field: 0..<6, digit: 6),
                      valid(row, field: 8..<14, digit: 14),
                      checkDigit(String(top[5..<30] + row[0..<7] + row[8..<15] + row[18..<29])) == row[29].wholeNumberValue
                else { continue }
                return result(top, code: code, expiry: String(row[8..<14]))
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

    /// `code` is the document code: P for a passport, I, A or C for an identity card or residence permit.
    private static func result(_ row: [Character], code: Character, expiry: String) -> MRZResult? {
        let country = String(row[2..<5]).replacingOccurrences(of: "<", with: "")
            .replacingOccurrences(of: "0", with: "O")
        guard country == "D" || country.count == 3, country.allSatisfy({ $0.isASCII && $0.isLetter }),
              expiry.allSatisfy(\.isNumber),
              let month = Int(expiry.dropFirst(2).prefix(2)), (1...12).contains(month),
              let day = Int(expiry.suffix(2)), (1...31).contains(day) else { return nil }
        let info = CardInfo(documentType: code == "P" ? loc("Passport") : loc("ID card"),
                            country: country == "D" ? "DEU" : country,
                            expiry: DocumentExpiry.parse(expiry), hasBack: code == "P" ? false : nil)
        return MRZResult(info: info, expiry: expiry)
    }
}

public enum DocumentRecognition {
    public static let maxPromptCharacters = 600
    /// A cold on-device session took 5–7.5 s to name a card (macOS 27); the type arrives in the background.
    public static let modelTimeout = Duration.seconds(15)
    private static let modelTurn = ModelTurn()

    public static func prompt(_ lines: [String]) -> String {
        // No MRZ line: it carries the holder's name and numbers, and the model now also sees MRZ cards.
        let titles = lines.filter { line in line.contains(where: \.isLetter) && !line.contains("<") }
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

    /// Reads a small blank image once. The first accurate read of a fresh install builds Vision's text model, which
    /// took 57 s (CPU or not) while every later read takes 0.3 s, and other reads wait for it meanwhile; done at
    /// launch, it is ready by the first card. Blocking Vision work: call only on ImageProcessor's dispatch queue.
    public static func warmUp() {
        guard let context = CGContext(data: nil, width: 64, height: 64, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
        else { return }
        context.setFillColor(gray: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        guard let blank = context.makeImage() else { return }
        let request = VNRecognizeTextRequest.onCPU()
        request.recognitionLevel = .accurate
        try? VNImageRequestHandler(cgImage: blank, options: [:]).perform([request])
    }

    /// Blocking Vision work: call only on ImageProcessor's dispatch queue.
    public static func recognizedLines(_ image: ScanImage, languageCorrection: Bool = true) throws -> [TextLine] {
        let pixels = image.pixelSize
        let working = image.scaled(by: min(1, 2000 / max(pixels.width, pixels.height, 1))) ?? image
        let request = VNRecognizeTextRequest.onCPU()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = languageCorrection
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(cgImage: working.cgImage, options: [:]).perform([request])
        return (request.results ?? []).compactMap { observation in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return TextLine(text: text, boundingBox: observation.boundingBox)
        }
    }

    /// `lines` are read without language correction, as the MRZ needs; `titleLines`, read with it, give the model
    /// titles spelt right ("PASSPORT", not "PASSP0RT").
    public static func recognize(
        _ lines: [String], titleLines: [String]? = nil, useModel: Bool = true,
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
        // The MRZ gives the facts (expiry, no back for a passport) and a plain fallback type. A known title names
        // the card at once; the model names any other card as the card does.
        let fallback = mrz?.info
        let titleText = titleLines ?? lines
        if let known = KnownDocuments.match(titleText) ?? KnownDocuments.paymentCard(titleText) {
            return CardInfo(documentType: known, country: fallback?.country, expiry: fallback?.expiry,
                            hasBack: fallback?.hasBack)
        }
        guard useModel, !Task.isCancelled else { return fallback }
        let text = prompt(titleLines ?? lines)
        guard !text.isEmpty else { return fallback }
        trace.record(.modelClassify, state: .running)
        report(trace)
        await modelTurn.acquire()
        defer { modelTurn.release() }
        guard !Task.isCancelled else {
            trace.record(.modelClassify, state: .failed)
            report(trace)
            return nil
        }
        // Unstructured tasks let the deadline return even if the model ignores cancellation.
        let race = RecognitionRace()
        let modelStart = clock.now
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                race.install(continuation)
                let model = Task { race.finish(await classifier(text)) }
                let timer = Task {
                    try? await Task.sleep(for: modelTimeout)
                    race.finish(nil)
                }
                race.add([model, timer])
            }
        } onCancel: { race.finish(nil) }
        let elapsed = modelStart.duration(to: clock.now)
        let outcome: RecognitionTrace.State = result != nil ? .done : elapsed >= modelTimeout ? .timedOut : .failed
        trace.record(.modelClassify, state: outcome, duration: elapsed)
        report(trace)
        guard !Task.isCancelled else { return nil }
        guard let result else { return fallback }
        return CardInfo(documentType: result.documentType ?? fallback?.documentType, country: fallback?.country,
                        expiry: fallback?.expiry, hasBack: fallback?.hasBack)
    }

    /// The document type the model gave, kept only when it looks like one: a few words, no digits, no MRZ filler.
    /// Longer text is more likely a line copied from the card (a name or an address) than a type. With `cardText`
    /// it must also be printed there: a card with no title otherwise got an invented one.
    public static func modelTitle(_ text: String?, printedIn cardText: String? = nil) -> String? {
        guard let text else { return nil }
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 40, clean.split(separator: " ").count <= 5,
              !clean.contains(where: \.isNumber), !clean.contains("<") else { return nil }
        // Word by word: a bank card's name and brand ("Sparkasse Maestro") sit on different lines.
        if let cardText, !clean.split(separator: " ").allSatisfy({ letters(of: cardText).contains(letters(of: String($0))) }) {
            return nil
        }
        return clean
    }

    /// Letters only, ignoring case and accents: "Carte-d'identité" and "CARTE D IDENTITE" match.
    public static func letters(of text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).filter(\.isLetter)
    }
}
