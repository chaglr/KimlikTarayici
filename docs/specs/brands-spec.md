# Other scanner brands (two parallel tasks)

Repo: a Swift 6.2 SwiftPM macOS 26 SwiftUI app; it scans over eSCL/AirScan. Read HANDOFF.md first.

Rules:
- Code in English. Keep View, State and Logic separate (logic in Sources/BeamScanCore).
- Strict concurrency. Use Swift Testing.
- `swiftlint --fix && swiftlint` must give 0 warnings.
- Strings go into Sources/BeamScanKit/Resources/Localizable.xcstrings:
  - Languages: en (source), tr, de, fr, es, it, nl and pl.
  - Use "extractionState": "manual" and "generatesSymbol": false.
  - Insert each entry textually in sorted position. Never re-serialize the file.
  - `swift Tools/check-strings.swift` must print OK.
- Fixtures for the user's HP are in Tests/BeamScanCoreTests/Fixtures/HP; tests load them via `Bundle.module`.

Do NOT:
- launch the app,
- contact any device or use the network,
- commit,
- edit outside your worktree.

Keep edits to shared files small.

## Task A: eSCL over TLS, brand-neutral texts, device tolerance
1. Discovery:
   - Browse `_uscans._tcp` (eSCL over HTTPS) as well as `_uscan._tcp`.
   - When a device announces both, prefer plain `_uscan`. Some devices (newer Epson and Canon) only offer `_uscans`.
   - Build https base URLs from `rs` and the port.
   - Add `_uscans._tcp` to Info.plist NSBonjourServices.
2. TLS trust:
   - These devices use self-signed certificates. Accept a server certificate only for hosts that are
     private or link-local addresses or `.local` names, through a `URLSessionDelegate` on the eSCL session.
   - Pin the certificate on first use per scanner id (trust on first use): store its SHA-256 in UserDefaults
     and reject a changed certificate with a clear error.
   - Never accept arbitrary public hosts.
   - Manual IP entry: accept `https://` as well.
3. Brand-neutral texts:
   - Remove "HP" and HP model names from user-facing strings, Info.plist usage descriptions and
     InfoPlist.xcstrings. Keep the HP-specific code paths (LEDM details).
   - Update every translation.
4. Tolerance:
   - If the scanner offers no `image/jpeg` for the platen but offers `application/pdf`, request PDF.
     `ImageLoader`/`ScanImage.load` already rasterizes PDF.
   - If a region scan comes back clearly larger than the requested region (the device ignored the offsets
     and returned the whole glass), crop the requested region locally. Detect this by comparing the pixel size
     to the expected region size at the dpi, with a tolerance.
   - Send `pwg:Version` from the capabilities (already done). Keep the JPEG-first behaviour for devices that offer it.
5. Tests:
   - `_uscans` URL building.
   - The private-host check (10/8, 172.16/12, 192.168/16, 169.254/16, IPv6 fe80::/10 and fc00::/7, *.local),
     including public hosts being rejected.
   - The pin storage logic.
   - PDF format selection.
   - The ignored-region crop.

## Task B: brand-neutral printer status via IPP
1. BeamScanCore `IPPClient.swift`: a minimal IPP/1.1 Get-Printer-Attributes over HTTP POST,
   `Content-Type: application/ipp`, to `http://host:631/ipp/print`.
   - The path comes from the `_ipp._tcp` TXT `rp` when known. Otherwise try `/ipp/print`, then `/ipp`.
   - HP also answers on port 80, but use 631 first.
   - Encode the request yourself: version 1.1, operation 0x000B, the attributes-charset and
     attributes-natural-language operation attributes, printer-uri, and requested-attributes for
     printer-state, printer-state-reasons, marker-names, marker-levels, marker-colors, marker-types,
     printer-make-and-model.
   - Decode the response, handling integer, enum, keyword, name, text and uri tags, 1setOf
     (additional values with an empty name), and skipping unknown tags safely with bounds checks.
     Fuzz-safe: never trap on malformed input. Cap the size at 1 MB. Timeout 3 s. Read-only: only this
     operation.
2. Model:
   - Generalize the existing `HPPrinterStatus` (Sources/BeamScanCore/HPDeviceInfo.swift) into a
     brand-neutral `PrinterDetails`:
     - ink and toner levels (name, percent, color hex),
     - power save or sleeping,
     - attention items,
     - power settings (HP only).
   - Map IPP printer-state-reasons to the existing attention items: media-empty, media-jam, toner-low,
     marker-supply-low, marker-supply-empty, cover-open, door-open, input-tray-missing, and others. Also
     treat `-warning`, `-error` and `-report` suffixes. Map printer-state 3 (idle), 4 (processing) and
     5 (stopped).
   - marker-levels of -1, -2 or -3 mean unknown; show no percent for them.
3. `PrinterMonitor`:
   - Fetch HP LEDM first. If that fails (a non-HP device), use IPP.
   - Same 60 s cadence as now.
   - Read the popover (`Views/PrinterStatusView.swift`) and keep it working with `PrinterDetails`.
     Label ink by the marker name or color.
4. Tests:
   - Encode a request and check its bytes.
   - Decode a hand-built IPP response: levels, reasons, 1setOf, an unknown tag.
   - Truncated and garbage input give nil without crashing.
   - The reason mapping.
   - The existing HP tests must still pass.

Finish with a summary of at most 10 lines: files, decisions, and what is unverified.
