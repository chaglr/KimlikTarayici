# TODO (continue from here in a fresh session)

State: HEAD after commits 9b8eb53, dfc5693, fb58a87, 795fd38, ed43304, 067bd3f, which together fixed the 13 Codex review findings. Build and swiftlint are clean.

## 1. Test hang (blocking)
- `swift test` passes 154 tests and then hangs. It is stopped by `perl -e 'alarm 300; exec @ARGV' swift test`.
- The tests that never finish are the Vision/Deskew ones: `tiltedCardComesOutStraightLandscapeAtRealSize`, `dustAroundTheCardChangesNeitherAngleNorSize`, `inkRectangleFindsTiltAndSizeWithoutVision`, `upsideDownCardIsTurnedByItsText`, `straightenedCardHasNoDarkBorder`, `previewRegionKeepsTiltedCardCorners`, `autoCropFindsCard`, and also the new `allEXIFOrientationsComeOutUpright`.
- Suspects, all from commit 9b8eb53:
  - The InkRectangle dilation-radius clamp.
  - `Int(saturating:)`.
  - `ScanImage.flippedHorizontally`.
  - The finite-DPI change.
- Possible alternative cause: Vision suites running in parallel and deadlocking. Check that every Vision suite is `.serialized`.
- Before running tests: `pkill -f swiftpm-testing-helper`, because leftover helpers compete for the CPU.
- Bisect with `git stash` / `git checkout 9b8eb53~1 -- Sources/KimlikCore`, or run with `--filter <suite>` to locate the hang.

## 2. Verify in the app (needs the user and the printer)
- The ad-hoc re-sign may reset the Local Network permission. The scanner showed "Unreachable" even though curl got 200.
- Batch:
  - The inline "One PDF / Separate pages" choice.
  - Changing the choice later with "How to Save?".
  - A 2-page PDF for 5 to 8 cards.
- The single-mode "N IDs found" alert followed by Scan as Batch.
- The language picker (Settings > General) and Restart.
- Keyboard and VoiceOver cropping.
- Real-size print: the card must measure 85.6 mm.
- The crash fix (ImageProcessor without a custom executor): watch for new reports in `~/Library/Logs/DiagnosticReports/KimlikTarayici-*`.

## 3. Open minor items
- Device picker: when the remembered scanner is asleep, the selection is not in the list. Show an "(offline)" item.
- A manual crop keeps the auto-measured cardSize. Clear or recompute it after a crop.
- Decide the stall timeout: 300 s now, 90 s is the alternative.

## 4. Proposal: Apple Intelligence (user asked, not approved yet)
- Use the Foundation Models framework (on-device LLM, macOS 26) together with Vision OCR. Everything stays on device, which fits ID privacy.
- a) Smart file names:
  - OCR the card text, then `@Generable struct CardInfo { docType, country, holderName? }`.
  - Suggested name example: "Personalausweis_DE_2026-10-09".
  - The user confirms the name; nothing is saved silently.
- b) Document-type label on each card in the rail and the batch list, e.g. passport, ID card, driving licence or residence permit.
- c) Batch pairing check: warn when a back does not match its front by document type.
- Keep it deterministic where possible: MRZ parsing and expiry dates use plain code, not the LLM.
- Check availability with `SystemLanguageModel.default.availability` and fall back silently.
- Do not store OCR text and do not send anything off the device.
