# Task: HP printer details in the printer status popover (read-only)

Repo: Swift 6.2 SwiftPM macOS 26 app. Read HANDOFF.md first. Code in English, View/State/Logic separation,
strict concurrency (@MainActor UI, Sendable models), Swift Testing, `swiftlint --fix && swiftlint` 0 warnings.

## Background (probed on the user's HP OfficeJet 5200, see Tests/KimlikCoreTests/Fixtures/HP/*.xml)
Besides eSCL (port 8080) the printer serves HP LEDM XML on port 80 at the same host:
- `/DevMgmt/ProductStatusDyn.xml`: `StatusCategory` values, e.g. `inPowerSave`, `ready`, `cartridgeLow`,
  `cartridgeVeryLow`, `cartridgeMissing`, `scannerAdfJam`, `scannerAdfDoorOpen`, `trayEmptyOrOpen`,
  `jamInPrinter`, `closeDoorOrCover`, `shuttingDown`. The full list is in ProductStatusCap.xml.
- `/DevMgmt/ConsumableConfigDyn.xml`: per cartridge `ConsumableLabelCode` (CMY, K),
  `ConsumablePercentageLevelRemaining`, `MeasuredQuantityState`.
- `/DevMgmt/ProductConfigDyn.xml`: `PowerSaveTimeout` (e.g. 5minutes), `AutoOffTime` (e.g. 2hours),
  `AutoOffTimeSetting` (enabled/disabled).
- Non-HP scanners do not have these: a 404, a timeout or garbage means no details, shown silently.

## Build
1. KimlikCore `HPDeviceInfo.swift`:
   - Parsers using the existing `ESCLXMLNode`, which is namespace-agnostic.
   - `HPPrinterStatus` with: the categories, as known enum cases plus a raw fallback; `isInPowerSave`;
     ink levels `[InkLevel(label, percent, state)]`; and power settings (sleep after, auto-off after, enabled).
   - Turn "5minutes" and "2hours" into a `Duration` or minutes.
   - Fetch with a short timeout (3 s) via `URLSession` and a size cap. Use a URLSession test seam like
     `ESCLClient`'s, with the existing `StubProtocol` in tests.
   - Only GET. NEVER send PUT/POST to the printer.
2. State: `PrinterMonitor` (Sources/KimlikTarayici/State) fetches the HP details:
   - When the scanner answers after not answering, then at most every 60 s.
   - Store them in an observable `deviceInfo`.
   - It must not slow or break the eSCL status check.
3. UI: `Views/PrinterStatusView.swift` (the existing popover). Add compact sections, only when data exists:
   - Ink: a small horizontal gauge per cartridge, labelled "Color" for CMY and "Black" for K, with the
     percentage. Use `Gauge` or `ProgressView`, with VoiceOver values.
   - Power: e.g. "Sleeps after 5 min · turns itself off after 2 h idle". When auto-off is enabled, add a hint:
     "To keep the scanner reachable, set Auto-Off to Never in the printer's settings." Add a button that opens
     the existing printer web page (`PrinterMonitor.webPage`).
   - Attention list: localized short texts for the important categories (ink low or very low, cartridge
     missing, ADF jam, ADF door open, paper tray empty or open, paper jam, close door or cover). The rest are
     ignored.
   - While in power save, show "Asleep: wakes up when you scan" next to Ready.
   Follow the existing Theme and Design components. HIG-compliant, Dynamic Type friendly.
4. Strings: add every new user-facing string to Sources/KimlikTarayici/Resources/Localizable.xcstrings in
   en (source), tr, de, fr, es, it, nl and pl.
   - Use "extractionState": "manual" and "generatesSymbol": false.
   - Insert each entry textually in sorted position. Do NOT re-serialize the file.
   - `swift Tools/check-strings.swift` must print OK. Keep docs ASCII.
5. Tests (Swift Testing): parse the fixtures. Load them as test resources: add `resources: [.copy("Fixtures")]`
   to the test target in Package.swift and use `Bundle.module`. Expect:
   - ink CMY 40 and K 90;
   - inPowerSave true;
   - sleep 5 minutes, auto-off 2 hours and enabled.
   Also test that garbage or empty input gives nil or empty, and the duration parsing.

## Constraints
- Do NOT launch the app, contact the printer or use the network. Do NOT commit.
- SwiftPM build and test may fail inside your sandbox. Make the code type-check where possible; I will build and
  test outside.
- End with a summary of at most 8 lines: the files, your decisions, and what is unverified.
