# New scan modes (two parallel tasks)

Repo: a Swift 6.2 SwiftPM macOS 26 SwiftUI app for an HP OfficeJet 5200 over eSCL. Read HANDOFF.md first.

Rules:
- Code in English. Keep View, State and Logic separate (logic in Sources/BeamScanCore).
- Strict concurrency: @MainActor for UI, Sendable models. Use Swift Testing.
- `swiftlint --fix && swiftlint` must give 0 warnings. Pipe builds through xcbeautify.
- Vision and Core Image never run on the Swift cooperative pool. Use `ImageProcessor` (its private dispatch queue).
- Never use `isolated deinit` on NSView subclasses.

Strings:
- Every new user-facing string goes into Sources/BeamScanKit/Resources/Localizable.xcstrings.
- Languages: en (source), tr, de, fr, es, it, nl and pl.
- Use "extractionState": "manual" and "generatesSymbol": false.
- Insert each entry textually in sorted position. Never re-serialize the file.
- `swift Tools/check-strings.swift` must print OK. Docs stay ASCII.

Do NOT:
- launch the app,
- contact the printer or use the network,
- commit,
- edit outside your worktree.

The scanner's real capabilities are in Tests/BeamScanCoreTests/Fixtures/HP/ScannerCapabilities.xml, which tests can load through `Bundle.module`. They include:
- Platen up to 1200 dpi.
- An ADF (simplex, 35 sheets, up to 600 dpi, paper-loaded detection via `scan:AdfState` ScannerAdfLoaded/Empty).
- Intents: Document, Photo, Preview, TextAndGraphic.
- BrightnessSupport and ContrastSupport (0-2000, normal 1000).
- MaxScanRegions 1.

Both tasks add a case to `ScanMode` (State/BatchSession.swift) and to the mode picker in TopBar. Keep those
shared edits small: put your code in NEW files (State/<Mode>Controller.swift, Views/<Mode>Workspace.swift,
BeamScanCore/<Mode>.swift) and only add your case and its branch where the existing code switches on the mode.

## Task A: Photos mode (old photographs at the highest resolution)
- Flow:
  - The user places one or more photos on the glass and clicks "Scan Photos".
  - A quick preview pass (reuse ScanController's preview, which already sends Intent Preview) locates each
    photo. Reuse or extend MultiCard/AutoCrop detection. Photos are rectangles of any size from about
    3x3 cm up to A4, not only ID-1, so make the size limits a parameter.
  - Then each photo's region is scanned separately (MaxScanRegions is 1). Use the highest platen resolution
    (1200 dpi on this scanner), color, Intent Photo. If no photo is found, scan the whole glass at 600 dpi
    instead (1200 dpi of the full glass is about 143 MP, too large).
- Timeouts:
  - A high-resolution region scan can take minutes before the first byte arrives, so create that
    `ESCLClient` with a longer `requestTimeout`: 300 s for scans of 600 dpi and up. Name it as a constant.
  - Mind `ESCLClient.maxImageBytes` and the ImageLoader pixel limit. Raise them only if a 1200 dpi
    10x15 cm photo (about 4700x7100 px) would not fit. It should fit.
- Processing:
  - Deskew and crop each photo using the existing Deskew/InkRectangle code, with a parameterized size.
  - Keep the full resolution. Never downscale for output.
- Output:
  - A list of photo thumbnails in the workspace.
  - "Save Photos" asks for a folder (reuse the existing folder-export patterns) and writes one file per
    photo: JPEG at quality 0.95 by default, with 1200 dpi metadata; TIFF optional; and an option in the
    workspace to rotate a photo by 90 degrees.
  - File names: Photo_<date>_<n>.
- Progress: the existing progress overlay and phases should show per photo, e.g. "Photo 2 of 3".
- Tests: photo detection on synthetic images with several rectangles of different sizes, the region and
  resolution choice, and the file naming.

## Task B: Documents mode (ADF, A4 pages) + brightness/contrast
- Documents mode:
  - The user loads paper in the ADF and clicks "Scan Documents".
  - Check `ScannerStatus.adfLoaded`. If it is empty, show a hint to load the paper face up, or offer the
    glass for a single page.
  - Job XML with `<pwg:InputSource>Feeder</pwg:InputSource>`, A4 size, 300 dpi default (ADF max 600),
    and Intent Document or TextAndGraphic when offered.
  - Fetch `NextDocument` repeatedly until 404 (ADF done). Each response is one page.
  - Handle the ADF statuses: jam and door open come from `scan:AdfState` values such as ScannerAdfJam and
    ScannerAdfDoorOpen. Show clear messages.
  - Pages are shown as thumbnails and can be reordered, deleted or rotated.
  - "Save PDF" writes one multi-page A4 PDF using the existing PDFComposer at real size. No card logic,
    no deskew.
  - Also allow "Add pages" (another ADF pass) and a single glass page.
- `ESCLClient`: add the input source and multi-page fetching cleanly. Keep `scanPlaten` behaviour unchanged.
  Use a longer timeout for a multi-page job if needed.
- Brightness and contrast:
  - Two sliders in Settings > Scanner, shown only when the scanner reports Brightness/ContrastSupport.
  - Parse min, max and normal into `ScannerCapabilities`.
  - Include them in every scan's job XML (`scan:Brightness`, `scan:Contrast`) only when they differ from
    normal, clamped to the reported range.
  - Store them in `OutputSettings`, with a Reset button.
- Tests:
  - Feeder job XML, multi-page fetch until 404 using the existing `StubProtocol`, the ADF state parsing,
    and the brightness and contrast XML and clamping.
  - Do not break the existing tests.

Finish with a summary of at most 10 lines: files, decisions, and what is unverified.
