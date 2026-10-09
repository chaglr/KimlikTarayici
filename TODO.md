# TODO (continue from here in a fresh session)

State: test hang fixed (see 1). Earlier: commits 9b8eb53, dfc5693, fb58a87, 795fd38, ed43304, 067bd3f, which together fixed the 13 Codex review findings. Build and swiftlint are clean.

## 1. Test hang: fixed
- Cause: `createJob` resent a lost POST /ScanJobs forever while the status looked idle. The test status XML had two root elements, so the lenient parser never saw the `JobUri` → infinite loop (a real device could hit it too).
- Fix: at most `ESCLClient.lostPostRetries` (2) resends, plus a new bounding test. `swift test` runs 145 tests in about 35 s.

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
- Done: the device picker shows "Saved Scanner (Offline)", and a manual crop sets cardSize.
- Done: the stall timeout is now 90 s (`ESCLClient.stallTimeout`). The user chose it.
  - Watch whether a 1200 dpi whole-glass scan times out before the first byte arrives.

## 4. Apple Intelligence: done (merged)
- `DocumentRecognition` runs Vision OCR on its own queue, then the MRZ (TD1, TD2 and TD3, including extended document numbers).
- When there is no MRZ, Foundation Models classifies the card. Only 1500 characters go to the model. If the model is unavailable, it falls back silently.
- The suggested file name pre-fills the save panel. Each card in the rail and the batch list shows its document type.
- The pairing warning is computed from the cards, so it clears when a card is fixed or removed.
- Check in the app, which needs Apple Intelligence on: a German ID, a passport, a driving licence (no MRZ, so the model path), and a mismatched batch back.
- TD2 (2 × 36 characters, including extended document numbers) is supported too.

## 5. Done on 2026-10-09 (orchestrated: Codex + Claude subagents + Gemini review)
- Remembered scanner address is verified by its eSCL UUID / make-and-model before reuse (Codex; reviewed and fixed).
- Accessibility/HIG pass on the views; dead code removed and magic numbers named (no behaviour change).
- Old Turkish-named .app moved to the Trash; stale worktrees removed. 159 tests green.
- Left for the user: confirmation for deleting a template, VoiceOver reading of the check/dash marks in the card list, and the small dismiss button on the warning banner.

## 6. Done later on 2026-10-09
- Photos mode (1200 dpi per-photo region scans), Documents mode (ADF multi-page PDF), brightness and contrast,
  scan-mode setting (Photo, etc.), preview intent.
- Printer popover: HP LEDM details plus IPP for every brand (ink, sleep, attention, auto-off hint).
- eSCL over HTTPS (local-only TOFU pinning), brand-neutral texts, PDF fallback, ignored-region crop.
- In-app help (Help menu, cmd-?) in 8 languages: Resources/<lang>.lproj/Help.md. The Turkish file is the source.
- Unverified on devices: HTTPS scanners, IPP on non-HP printers, the 1200 dpi timing and memory, the ADF flow.
- Next options: App Store prep (Xcode project, sandbox entitlements, privacy manifest, real bundle id, demo
  mode), iOS target sharing KimlikCore (plus a VisionKit camera scan), and IPP `rp` from `_ipp._tcp` browsing.

## 7. Renamed to Beam Scan (2026-10-09)
- The display name is "Beam Scan" in every language. The build makes `Beam Scan.app`. The repo, the target, the
  executable name and the bundle id are unchanged (`local.kimliktarayici.app`); the bundle id changes during
  App Store prep.
- The new icon has a document, a photo and an ID card under a scan beam. Tools/make-icon-layers.swift renders the
  layers into Resources/AppIcon.icon/Assets.

## 8. State at end of session (2026-10-09 evening)
- Merged: Apple Intelligence preferences and speed (Settings › Intelligence), help section in 8 languages.
- Token rules: see the memory note "token-economy". Tools: Tools/delegate.sh, Tools/verify.sh, Tools/merge-strings.py.
- Next UI items:
  - mode picker text segments at normal widths,
  - the overlap when switching modes,
  - the Documents screen styling and its duplicate button and status,
  - an empty A4 preview placeholder,
  - drag and drop, the Delete key, the Share menu,
  - a first-run guide.
- Ideas: searchable PDF (OCR text layer), redaction mode (Germany).
- Device tests: everything in sections 2-7, plus the Intelligence toggles and the Local Network permission
  under the new name.
