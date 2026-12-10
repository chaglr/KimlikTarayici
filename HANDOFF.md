# Handoff — Beam Scan (local folder: KimlikTarayici)

State: see `git log` (main). Green at last run: build, swiftlint (0 violations), `Tools/check-strings.swift`, and 350 tests (`Tools/verify.sh`).

## Project
- Swift 6.2 SwiftPM app for macOS 27+, using SwiftUI and Liquid Glass. It scans ID cards from an HP OfficeJet 5200 over eSCL/AirScan (Bonjour `_uscan._tcp`).
- Code layout:
  - `Sources/BeamScanCore` holds the logic: eSCL client, deskew/crop, PageLayout/PagePlan, PDFComposer, MultiCard.
  - `Sources/BeamScanKit` holds the app: `State/` for the models and `Views/` for SwiftUI.
  - `Sources/BeamScan` is the Mac `main`. The targets were renamed from KimlikCore/KimlikTarayici; the bundle ids
    became `local.beamscan.app` / `.ios` and the process `BeamScan`. Settings saved under `local.kimliktarayici.app` were not migrated.
- Localization is done with String Catalogs (`Resources/*.xcstrings`). The source language is `en`, with 8 languages, and every entry has `generatesSymbol: false`.
- Rules:
  - The code must be entirely in English.
  - Keep View, State and Logic separate.
  - Use strict concurrency and Swift Testing.
  - Run `swiftlint --fix`.
  - Pipe builds through xcbeautify.

## Commands
```
./build.command                                   # builds "Beam Scan.app"
swift test                                        # Vision tests are .serialized
swiftlint
swift Tools/check-strings.swift
```

## Open tasks
0. Glass polish plan for the scan capsule and the type switch: `docs/plans/glass-dials-plan.md` (11 steps, two
   owner decisions; nothing built yet). Findings and decisions log: `UI_AUDIT.md`.
1. Final compliance check:
   - Swift 6 warnings set to 0.
   - Accessibility and HIG review.
   - Remove dead code and magic numbers.
2. Check the app visually after `./build.command`:
   - Light and dark mode.
   - Whether the scan button label in the `onAccent` colour is readable.
3. Do a real printer test: a single scan and a multi-card scan.
5. Decisions for the user:
   - Scan stall timeout: 90 s (`ESCLClient.stallTimeout`), the user decided.
6. Optional: remove the old Turkish-named .app folder and the scratchpad git worktree (`git worktree prune`).

## Known pitfalls
- Never use `isolated deinit` on an NSView subclass. It crashed the app; see ZoomableCanvas.
- Running Vision on the cooperative pool deadlocks. Use the `ImageProcessor` actor, which has a custom serial executor.

## UI refresh (committed; screens still to review)
Status as of the last session.
- Done and checked in the running app: native unified toolbar (`MainToolbar`), system colours in `Theme`, ID Cards screen as one window per card (front above back, ID-1 tiles, numbered in scan order), A4 sheet placeholder.
- A4 panel (`a4Panel` in `ContentView`) stays in the view tree and only its width animates (0 or 281 pt). Inserting/removing it made every toolbar item blink; the system `.inspector` broke the safe area under the toolbar (content slid under it, Photos lost its header). Measured: toolbar change during a toggle is 0.6 or less, was 14.
- Mode change is a short cross-fade; sliding plus fading left two screens overlapped.
- Status line is restored when returning to Single mode (`AppState.scanMode` didSet).
- Four parallel polish passes (Photos/Documents, rail/inspector, settings/sheets, effects) were done and merged; they were started on disjoint files (Photos/Documents, CardRail/OutputInspector, Settings/Help/Guide/sheets/Batch, effects/popovers/Theme). Merged and verified (lint, build, 275 tests, strings). Looked at in the running app: ID Cards and Photos. Still to look at: Documents, Settings, Help, Guide, sheets, popovers (the app window may be on another Space; click by coordinate and use `screencapture -l <windowID>`).
- Method that works for flicker: record with `screencapture -v -V <s>`, cut frames with AVAssetImageGenerator, diff the toolbar strip per frame.

## Shelved: scanner calibration (resume when the user has time)
Idea: replace the guessed edge and scale constants (`ScanTuning.edgeToleranceMillimetres` 1.2 mm, the "~2 mm" note) with measured values per scanner.
- The scanner cannot detect cards. Its capabilities (eSCL 2.63, OfficeJet 5200) list `EdgeAutoDetection` only for the feeder (BottomEdge), nothing on the glass. It reports risky margins (left 16, right 0, top 35, bottom 35 units of 1/300 in, about 1.4 / 0 / 3.0 / 3.0 mm) that the app does not read yet.
- A printed sheet measures scale X/Y and skew, but not edge loss (the printer cannot print within about 3 mm of the page edge). Edge loss is measured with a real ID card pressed into the glass corners; its ISO size (85.60 x 53.98 mm) also anchors the absolute scale.
- Step 0 is in the working tree, uncommitted: `Deskew.cutOut` logs the raw outline before snapping. Read it with
  `log stream --level debug --predicate 'subsystem == "local.beamscan.app"'`
  and scan one card in the top-left corner (A), in the middle (B) and in the bottom-right corner (C). B gives the scale error, A and C the lost millimetres per edge.
- Then, only if the numbers are large: a calibration wizard (Settings > Scanner > Calibrate: print sheet, scan sheet, card top-left, card bottom-right), a per-scanner profile, used for pixel-to-mm, the "card touches the edge" warning and region padding.

## Session 2026-10-29: autonomous improvements (committed, not pushed)
Built from a ranked idea list (product, UX and GPT-6 Astra reviewers), each verified and committed, then cross-reviewed (Claude Swift reviewer, Astra, glass-ui-reviewer) and fixed in 4b6527c.
- White card detected twice: print inside a card outline no longer grows into a second card (c6937d3).
- Glass: Cmd-1 kept out of Single mode, step-button tooltips, colorless scanner status symbols, drop overlay only for accepted drops.
- Undo for New Scan, card delete and rotate; a stale undo is refused with a status note. Save/print/cancel results show as a short notice.
- VoiceOver labels and announcements; From File button and drop hint in empty panes.
- Output sheet: Cmd-S/Cmd-P open it, One page / Separate files, opt-in black and white, optional PDF password (memory only), US Letter paper (locale default), opt-in purpose watermark burned into the card pixels and kept out of the OCR layer.
- Card focus: rotate the shown side and delete the card.
Not checked in the running Mac app (screen was locked); iPhone simulator empty state looked right in light and dark.

## Ideas left for the user to decide
Redaction (black out fields, must also remove the OCR text), "certified true copy" block, Shortcuts/App Intents scan, auto-Trash of old exports, readability (blur/glare) check, append to an existing PDF, front/back pairing repair, a "next customer" clear-all action, per-scanner calibration (above).

## Rounds 2 and 3 (2026-10-29, committed, not pushed)
- Output sheet stacks on iPhone and at accessibility text sizes; Photos/Documents grid selection, context menu (rotate, move, delete), undoable rotate/move, photo reorder.
- Clear All (confirmation, not undoable) from the File menu and every tab's done step; deletes private temp files.
- Readability chips ("May be blurred", "Glare"); blur threshold 0.05 measured on eight real cards (sharp 1.15-5.2).
- App Intent "Scan Cards to PDF" (fronts only); tried with the real scanner: 8 cards, one A4 page, 43 s.
- Card focus: manual crop and Redact on the Mac, Swap Back With / No back. Redaction burns pixels, becomes the original (Reset cannot undo it), the text layer is read from the redacted image, save/share wait for it.
- Open: Redact mode reuses Crop's VoiceOver texts ("Crop area", "Apply Crop"); none of the new controls was tried in the running Mac app (screen locked).

## Symmetry round 2 (2026-11-05, uncommitted)
- Shared type/dpi wheels retain tapped choices through settling, keep their selected content sharp above the glass lens, and preserve animated scrolling. The iPhone type switch uses global content geometry to correct its toolbar centre.
- Output sheets measure equal button slots before choosing a row, pin stacked actions below the scrolling form, and fit preview thumbnails. Step labels shrink on one line before wrapping; scanner headers, address rows and the import outline follow the symmetry spec.
- Stacked sheet buttons: one equal-width row when the widest title fits every slot, else Cancel and Print share a row above a full-width Save, else one per row (`GlassSheetButtonLayout`, in GlassPanes.swift). Phone photo/page previews in the sheet use the full row width.
- Checked: `Tools/verify.sh` green outside the sandbox; iPhone Duo simulator: wheel taps commit (type and dpi), selected item legible in light and dark, type wheel on the pane axis, no truncated sheet buttons, scanner header edges and both header titles aligned. Mac not looked at.
