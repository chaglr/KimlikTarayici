import Foundation
import Vision

/// Finds which way up a straightened card is by checking in which orientation its printed text reads
/// as real words. Only the word shapes are scored; the text itself is discarded.
public enum TextOrientation {
    /// Returns the image turned so its text reads normally, and how many quarter turns were applied. All four
    /// turns are compared, so a card put on the glass any way round, or a card printed upright (portrait), reads
    /// the right way.
    public static func upright(_ image: ScanImage) -> (image: ScanImage, quarterTurns: Int) {
        let pixels = image.pixelSize
        // Card backs carry small print; about 24 px per millimetre keeps it readable for the fast recogniser.
        guard let small = image.scaled(by: min(1, ScanTuning.textWorkingSize / Double(max(pixels.width, pixels.height, 1)))) else {
            return (image, 0)
        }
        let scores = [0, 1, 2, 3].map { turn in (turn, wordScore(readFast(rotated(small, quarterTurns: turn)))) }
            .sorted { $0.1 > $1.1 }
        // Turn only on a clear win, so cards with little text are never flipped by noise.
        guard let best = scores.first, best.0 != 0, best.1 >= ScanTuning.minimumOrientationScore,
              Double(best.1) >= ScanTuning.orientationWinFactor * Double(scores.dropFirst().first?.1 ?? 0),
              let turned = rotated(image, quarterTurns: best.0)
        else { return (image, 0) }
        return (turned, best.0)
    }

    /// Characters in clean tokens: words of letters that are ALL CAPS, lowercase or Capitalised, and
    /// numbers such as dates ("29.02.26", "10."). Upside-down text read by the fast recogniser comes
    /// out as mixed junk ("aNVIHasin3a", "9Z'Z0'6Z") and scores zero.
    static func wordScore(_ lines: [String]) -> Int {
        lines.flatMap { $0.split(whereSeparator: \.isWhitespace) }
            .map { String($0).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:()[]\"'")) }
            .reduce(0) { total, token in total + (isCleanWord(token) || isCleanNumber(token) ? token.count : 0) }
    }

    /// Three letters at least: sideways text comes out as many two-letter scraps ("LU", "Ln", "rn") that would
    /// otherwise outscore a few real words.
    private static func isCleanWord(_ token: String) -> Bool {
        guard token.count >= 3, token.allSatisfy(\.isLetter) else { return false }
        let rest = token.dropFirst()
        return token == token.uppercased() || token == token.lowercased()
            || (token.first?.isUppercase == true && rest == rest.lowercased())
    }

    /// Digits in groups separated by "." "/" or "-", e.g. dates and numbered fields.
    private static func isCleanNumber(_ token: String) -> Bool {
        token.count >= 2 && token.first?.isNumber == true
            && token.range(of: #"^[0-9]+([./-][0-9]+)*\.?$"#, options: .regularExpression) != nil
    }

    /// The fast recogniser does not auto-rotate, which is exactly what makes it useful here.
    static func readFast(_ image: ScanImage?) -> [String] {
        guard let image else { return [] }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .fast
        request.usesLanguageCorrection = false
        do {
            try VNImageRequestHandler(cgImage: image.cgImage, options: [:]).perform([request])
        } catch {
            Log.vision.error("Text recognition failed: \(error.localizedDescription, privacy: .public)")
        }
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    static func rotated(_ image: ScanImage, quarterTurns: Int) -> ScanImage? {
        (0..<quarterTurns).reduce(Optional(image)) { current, _ in current?.rotatedClockwise() }
    }
}
