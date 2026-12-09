import CoreML
import Foundation
import Vision

extension VNRecognizeTextRequest {
    /// A text request whose main stage stays off the Neural Engine, whose system compiler sometimes never answered.
    /// The first accurate read still builds a model once (57 s on a fresh install); `DocumentRecognition.warmUp`
    /// does that at launch.
    static func onCPU() -> VNRecognizeTextRequest {
        let request = VNRecognizeTextRequest()
        let cpu = MLComputeDevice.allComputeDevices.first { if case .cpu = $0 { true } else { false } }
        if let cpu { request.setComputeDevice(cpu, for: .main) }
        return request
    }
}

/// Finds which way up a straightened card is by checking in which orientation its printed text reads
/// as real words. Only the word shapes are scored; the text itself is discarded.
public enum TextOrientation {
    /// Returns the image turned so its text reads normally, and how many quarter turns were applied. The card
    /// always ends up landscape, the way it sits on the page: only the two turns that give a landscape image are
    /// compared, so a card put on the glass upside down or sideways reads the right way, and a card printed
    /// upright (portrait) is laid on its side.
    public static func upright(_ image: ScanImage) -> (image: ScanImage, quarterTurns: Int) {
        let pixels = image.pixelSize
        let turns = pixels.width >= pixels.height ? [0, 2] : [1, 3]
        // Card backs carry small print; about 24 px per millimetre keeps it readable for the fast recogniser.
        let small = image.scaled(by: min(1, ScanTuning.textWorkingSize / Double(max(pixels.width, pixels.height, 1))))
        let scores = turns.map { turn in (turn, wordScore(readFast(small.flatMap { rotated($0, quarterTurns: turn) }))) }
            .sorted { $0.1 > $1.1 }
        // Take the other turn only on a clear win, so cards with little text are never flipped by noise.
        let best = scores[0], other = scores[1]
        let clearWin = best.1 >= ScanTuning.minimumOrientationScore
            && Double(best.1) >= ScanTuning.orientationWinFactor * Double(other.1)
        let turn = clearWin ? best.0 : turns[0]
        guard turn != 0, let turned = rotated(image, quarterTurns: turn) else { return (image, 0) }
        return (turned, turn)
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
        let request = VNRecognizeTextRequest.onCPU()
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
