# Handoff — ID Scanner (KimlikTarayici)

State at commit 46f3e09. All of these are green: build, swiftlint (0 warnings), `Tools/check-strings.swift`, and 124 tests.

## Project
- Swift 6.2 SwiftPM app for macOS 26+, using SwiftUI and Liquid Glass. It scans ID cards from an HP OfficeJet 5200 over eSCL/AirScan (Bonjour `_uscan._tcp`).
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
3. Do a real printer test: a single scan and a multi-card (Çoklu) scan.
4. `Tools/make-icon.swift` still uses the old lime colour. Switch it to the accent #2EE6B8 and regenerate the icon.
5. Decisions for the user:
   - Scan stall timeout: it is 300 s now (URLSession). Change it to 90 s?
   - `lastScannerURL`: add a check that the saved scanner's UUID matches its model.
6. Optional: remove the old `Kimlik Tarayıcı.app` folder and the scratchpad git worktree (`git worktree prune`).

## Known pitfalls
- Never use `isolated deinit` on an NSView subclass. It crashed the app; see ZoomableCanvas.
- Running Vision on the cooperative pool deadlocks. Use the `ImageProcessor` actor, which has a custom serial executor.
