# Handoff — Beam Scan (repo: KimlikTarayici)

State: see `git log` (main). Green at last run: build, swiftlint (0 violations), `Tools/check-strings.swift`, and 270 tests (`Tools/verify.sh`).

## Project
- Swift 6.2 SwiftPM app for macOS 27+, using SwiftUI and Liquid Glass. It scans ID cards from an HP OfficeJet 5200 over eSCL/AirScan (Bonjour `_uscan._tcp`).
- Code layout:
  - `Sources/KimlikCore` holds the logic: eSCL client, deskew/crop, PageLayout/PagePlan, PDFComposer, MultiCard.
  - `Sources/KimlikTarayici` holds the app: `State/` for the models and `Views/` for SwiftUI.
- Localization is done with String Catalogs (`Resources/*.xcstrings`). The source language is `en`, with 8 languages, and every entry has `generatesSymbol: false`.
- Rules:
  - The code must be entirely in English.
  - Keep View, State and Logic separate.
  - Use strict concurrency and Swift Testing.
  - Run `swiftlint --fix`.
  - Pipe builds through xcbeautify.

## Commands
```
./build.command                                   # builds KimlikTarayici.app
swift test                                        # Vision tests are .serialized
swiftlint
swift Tools/check-strings.swift
```

## Open tasks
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
   - `lastScannerURL`: add a check that the saved scanner's UUID matches its model.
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
