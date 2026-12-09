# Beam Scan (GitHub: chaglr/BeamScan, local folder and package: KimlikTarayici)

Swift 6.2 SwiftPM app for macOS 27+ (SwiftUI, Liquid Glass). Scans ID cards from an HP OfficeJet 5200 over eSCL/AirScan (Bonjour `_uscan._tcp`) and lays them out on one A4 PDF.

## Layout
- `Sources/KimlikCore`: logic only (eSCL client, deskew/crop, PageLayout/PagePlan, PDFComposer, MultiCard).
- `Sources/KimlikTarayici`: app. `State/` holds models, `Views/` holds SwiftUI.
- `Sources/KimlikTarayici/Resources/*.xcstrings`: String Catalogs. Source language `en`, 8 other languages, every entry has `generatesSymbol: false`.

## iPhone
The iPhone app lives in its own repo, `chaglr/BeamScanIOS` (checked out next to this one at `../BeamScanIOS`). It only holds
the Xcode/Tuist shell; the UI and logic stay here. Keep `KimlikTarayici` (library) and `KimlikCore` building for iOS:
`Tools/verify.sh` includes the iOS simulator build. Platform differences use `#if os(macOS)` in this repo.

## Rules
- All code, comments, docs and identifiers are English. `Tools/check-strings.swift` fails on Turkish in the repo.
- Keep View, State and Logic separate. No AppKit panels, alerts or networking in State.
- Strict concurrency: `@MainActor` for UI, `Sendable` for models.
- Tests use Swift Testing (`@Test`, `#expect`), not XCTest.
- Run `swiftlint --fix` after edits (a hook does this for `.swift` files).
- Pipe build output through `xcbeautify`.

## Commands
```
./build.command                 # builds KimlikTarayici.app
swift test                      # Vision tests are .serialized
swiftlint
swift Tools/check-strings.swift
Tools/verify.sh                 # one line: lint, build, tests, strings
```

## Pitfalls
- Never use `isolated deinit` on an NSView subclass. It crashed the app; see ZoomableCanvas.
- Running Vision on the cooperative pool deadlocks. Use the `ImageProcessor` actor, which has a custom serial executor.

## Git
Remote is the public repo `chaglr/BeamScan` (SSH, MIT licence; renamed from KimlikTarayici). Commit locally when asked; push only on request.

See `HANDOFF.md` for current state and open tasks.
