# Task: on-device document recognition (Apple Intelligence)

Repo: ~/Developer/KimlikTarayici (Swift 6.2 SwiftPM, macOS 26, SwiftUI). Read HANDOFF.md first.

## Goal
After a card side is extracted, recognise the document on device and use it for:
a) Suggested file name, e.g. `2026-10-09_ID-Card` (the type in the document country's own words). It
   pre-fills the existing save panel's default name (see `CardDeck.fileBaseName`, `ExportService`). The user still confirms in the panel.
   Nothing is saved silently.
b) Document-type label on each card in the rail and in the batch list: passport, ID card, driving
   licence, residence permit, or other.
c) Batch pairing check: warn (non-blocking, in the existing status UI) when a back's document type
   differs from its front's.

## Design rules
- Logic in `Sources/BeamScanCore` (new file, e.g. `DocumentRecognition.swift`). State in `State/`, UI in `Views/`.
- Pipeline:
  1. Vision `RecognizeTextRequest` (or VNRecognizeTextRequest) on the extracted card image.
  2. Deterministic first: MRZ parsing (TD1/TD3: doc code P/I/A/C, issuing country, expiry) in plain Swift.
  3. Only if MRZ is missing, use Foundation Models: `@Generable struct CardInfo { docType (enum), country
     (ISO alpha-2/3 code, optional), localName (the document's own name as printed, optional) }`.
     Use a `LanguageModelSession` with short instructions.
  4. Check `SystemLanguageModel.default.availability`. When the model is unavailable, fall back silently
     to the MRZ/OCR heuristics (or no label).
- Never store OCR text or holder names. Keep only the `CardInfo` result in memory on the card entry.
  Never log the text (no `Log` with OCR content). Send nothing off the device.
- Verify every FoundationModels and Vision API against the SDK `.swiftinterface` files under
  `$(xcrun --show-sdk-path)/System/Library/Frameworks/FoundationModels.framework`. Do not guess signatures.
- Pitfall: Vision on the Swift cooperative pool deadlocks. Run Vision through the existing
  `ImageProcessor` work queue (see `ImageProcessor.swift`, `perform`/`run`). The model call is async and fine.
- Recognition runs in the background after extraction and must never block or slow the scan UI.
  Cancel it when the card is removed. A late result for a replaced image is dropped.
- Strict concurrency: @MainActor for UI state, Sendable models. The code is in English.
- User-facing strings: add them to `Resources/Localizable.xcstrings` with all 8 languages (en source, plus
  tr, de, fr, es, it, nl, pl). Use `"extractionState": "manual"` and `"generatesSymbol": false`, and insert
  each entry in sorted position without reformatting the file. Then run `swift Tools/check-strings.swift`.
- File name: ASCII-safe, through the existing `ASCIIName`/`FileNaming` helpers. Use the date of the scan.

## Tests (Swift Testing, in Tests/BeamScanCoreTests)
- MRZ parser: TD1 and TD3 samples, check digits, garbage input, and lines with OCR noise
  (O and 0, < spacing).
- Name builder and type mapping. Do not test the LLM itself.

## Constraints
- Do NOT launch the app, touch the printer, or use the network. Do NOT git commit or push.
- Before finishing, run all of these, and they must be green:
  - `swiftlint --fix && swiftlint` (0 warnings)
  - `swift build 2>&1 | xcbeautify`
  - `pkill -f swiftpm-testing-helper; perl -e 'alarm 400; exec @ARGV' swift test`
- Finish with a short summary: the files changed, the decisions you made, and anything unverified.
