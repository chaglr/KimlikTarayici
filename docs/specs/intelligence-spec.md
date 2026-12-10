# Task: Apple Intelligence as fast and user-controlled

Repo: a Swift 6.2 SwiftPM macOS 26 app. Read HANDOFF.md and Sources/BeamScanCore/DocumentRecognition.swift first.

Rules:
- Code in English. Keep View, State and Logic separate (logic in BeamScanCore).
- Strict concurrency. Use Swift Testing.
- `swiftlint --fix && swiftlint` must give 0 warnings.
- Strings go into Localizable.xcstrings:
  - Languages: en, tr, de, fr, es, it, nl, pl.
  - Use "extractionState": "manual" and "generatesSymbol": false.
  - Insert each entry textually in sorted position. Never re-serialize the file.
  - `swift Tools/check-strings.swift` must print OK.

Do NOT:
- launch the app,
- contact devices or use the network,
- commit.

Verified FoundationModels API (macOS 26 SDK):
- `LanguageModelSession.prewarm(promptPrefix: Prompt? = nil)`.
- `GenerationOptions(samplingMode: .greedy, temperature: nil, maximumResponseTokens: Int?)`.
- `SystemLanguageModel.default.availability`:
  - `.available`
  - `.unavailable(.deviceNotEligible | .appleIntelligenceNotEnabled | .modelNotReady)`
- `supportsLocale(_:)`.
- A session handles one request at a time.

## 1. User preferences (persisted, State)
Add a new `IntelligenceSettings` (@MainActor @Observable, UserDefaults) with:
- `useAppleIntelligence`: master switch, default true. It only gates the on-device language model. When it is
  off, recognition uses MRZ and printed-title rules only and never touches FoundationModels.
- `recognizeDocuments`: default true. Recognition as a whole: the type label, the pairing check and
  everything below. When it is off, no OCR runs at all.
- `suggestFileNames`: default true.
- `autoSelectTemplate`: default true (new, see 4).
- `warnExpired`: default true (new, see 5).

Put the gating decisions in a pure BeamScanCore `RecognitionPolicy` so they can be tested.

## 2. Settings UI: new "Intelligence" tab (symbol "sparkles") in SettingsView
- Availability line: "Apple Intelligence is ready", "turned off in System Settings", "not available on this
  Mac", or "model is still downloading". When it is turned off, add a button that opens System Settings.
- Toggles, each with a one-line caption saying what it does and whether it uses the model or only on-device
  rules:
  - recognizeDocuments,
  - useAppleIntelligence (disabled when recognizeDocuments is off),
  - suggestFileNames,
  - autoSelectTemplate,
  - warnExpired.
- A privacy note: "Everything stays on this Mac. Recognized text is never saved."

## 3. Speed
- Keep the deterministic fast path first: MRZ, then the exact printed title. If either gives the type, the
  model is NOT called.
- `ModelWarmer`: keep one prewarmed `LanguageModelSession`, with the same instructions as now, ready.
  - Prewarm it when a scan starts (the preview phase), but only if the setting is on and the model is available.
  - `take()` hands it out and immediately prepares the next one.
  - No model work when the setting is off.
- Call with `GenerationOptions(samplingMode: .greedy, maximumResponseTokens: 60)`.
- Prompt: at most 600 characters, built from the first lines that contain letters (titles are near the top).
  Drop lines that are pure digits or MRZ-like (`<` heavy).
- Hard timeout of 4 s. Race the model against `Task.sleep`, cancel the loser, and fall back to the rule
  result. Make it a named constant.
- Cache the result per image (the same `CGImage` identity) so re-renders and edits that do not change the
  pixels never re-run it.
- Everything stays off the main actor and never blocks the scan UI. Vision stays on ImageProcessor's
  recognition queue.

## 4. Auto template
- When recognition gives a type, autoSelectTemplate is on, and the user has not chosen a template for that
  card, set the built-in template of the same `DocumentTemplate.Kind` from the document country's set
  (`DocumentTemplate.builtIn(for:)`):
  - idCard: Personalausweis (DE), Kimlik Karti (TR), Carte d'identite (FR), DNI (ES), ID Card (generic),
  - passport: Reisepass, Pasaport, Passeport, Pasaporte, Passport (no back side),
  - drivingLicence: Fuehrerschein, Ehliyet, Permis de conduire, Permiso de conducir, Driver's License,
  - residencePermit: Aufenthaltstitel, Ikamet Izni, Titre de sejour, TIE, Residence Permit.
- Look the templates up by their `kind`, not by display text.
- Show a short status, e.g. "Recognized as passport. Template set."
- Never override a manual choice. Keep the mapping as a pure function in BeamScanCore.

## 5. Expiry warning
- MRZ parsing already reads the expiry (YYMMDD). Carry it in memory as `CardInfo.expiry: Date?`
  (Gregorian, UTC, century 20YY).
- When warnExpired is on and the expiry is before today, show a warning in the existing banner:
  "This document expired on <localized date>." Never store it.

## 6. Tests (BeamScanCore)
- RecognitionPolicy: every combination of the gating settings.
- The prompt trimming: limit, line filtering, order.
- Expiry parsing and the expired check with a fixed "today".
- The template mapping.
- That the rule fast path skips the model: inject a classifier closure and assert it is not called.

## 7. Help
Do not edit the Help.md files; I will update them.

Finish with a summary of at most 10 lines: files, decisions, and what is unverified.
