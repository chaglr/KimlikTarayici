<p align="center">
  <img src="Design/IconLayers/rendered-macos.png" width="128" alt="Beam Scan app icon">
</p>

<h1 align="center">Beam Scan</h1>

<p align="center">
  <b>ID cards, passports, documents and photos, from any AirScan scanner to a true-to-size PDF.</b><br>
  Native SwiftUI · Liquid Glass · On-device recognition · No driver, no cloud
</p>

<p align="center">
  <img alt="macOS 27+" src="https://img.shields.io/badge/macOS-27%2B-black?logo=apple">
  <img alt="iOS 27+" src="https://img.shields.io/badge/iOS-27%2B-black?logo=apple">
  <img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white">
  <img alt="Strict concurrency" src="https://img.shields.io/badge/concurrency-strict-F05138">
  <img alt="Languages" src="https://img.shields.io/badge/languages-8-0A84FF">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-green"></a>
</p>

<p align="center">
  <img src="docs/images/mac-cards.png" width="860" alt="Beam Scan on macOS with six demo ID cards, fronts and backs, scanned in one batch">
</p>

<p align="center">
  <a href="#features">Features</a> ·
  <a href="#screenshots">Screenshots</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#getting-started">Getting started</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#project-layout">Project layout</a>
</p>

---

Beam Scan talks to network scanners directly over **eSCL / AirScan**, so you don't need a driver, Image Capture or a vendor app. Put a few cards on the glass and press scan. Beam Scan finds each card, straightens it, cuts it at its real size, pairs fronts with backs and lays everything out on A4 or US Letter pages, ready to save, share or print at 100 %.

It was built and tested against an HP OfficeJet 5200. Most network scanners from Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh and Lexmark speak AirScan too. A built-in **Demo Scanner** lets you try every step without hardware.

## Features

<table>
<tr>
<td width="50%" valign="top">

### 🪪 Scanning
- **ID cards and passports**, one at a time with guidance or several at once. Backs are matched to fronts by their position on the glass.
- **Documents**: multipage scans from the document feeder (ADF), with reorder, rotate and delete.
- **Photos**: each print on the glass is detected and scanned on its own at high resolution, then saved as JPEG or TIFF.
- **Auto-discovery** over Bonjour (`_uscan._tcp`), or connect by IP. A live status shows ink, sleep, paper jams and an open feeder cover.

</td>
<td width="50%" valign="top">

### ✂️ Image processing
- A quick preview finds the card, then only that area is scanned at full resolution.
- Deskew and a tight cut at the ISO ID-1 size (85.60 × 53.98 mm) with rounded corners.
- Upside-down cards are turned by their text.
- Blur and glare warnings.
- Per-scanner calibration of the edges each scanner loses.

</td>
</tr>
<tr>
<td width="50%" valign="top">

### 🧠 On-device recognition
- Reads the MRZ of passports, ID cards and residence permits (TD1, TD2, TD3) and verifies the check digits.
- Without an MRZ, document-title rules and, when enabled, **Apple Intelligence** (Foundation Models, on device) estimate the type and country.
- Suggests file names and templates, warns about expired documents and flags a back that doesn't match its front.

</td>
<td width="50%" valign="top">

### 📄 Output
- True-scale PDF pages: real size or normalised to ID-card size, laid out automatically, stacked or side by side.
- One PDF or separate files, file-size limits (1, 2 or 5 MB), black and white, and searchable PDFs (OCR) for documents.
- **Redaction** that also removes the text from the PDF's text layer, an optional purpose watermark and an optional PDF password.
- Save, share, print, or use the *Scan Cards to PDF* Shortcuts action.

</td>
</tr>
</table>

Available in English, German, French, Spanish, Italian, Dutch, Polish and Turkish.

## Screenshots

<table>
<tr>
<td width="50%"><img src="docs/images/mac-focus.png" alt="Card focus view showing the front and back of one demo card side by side"></td>
<td width="50%"><img src="docs/images/mac-output.png" alt="Output sheet with a page preview, paper, file size, watermark, black and white and PDF password options, and three layout choices"></td>
</tr>
<tr>
<td align="center"><sub><b>Card focus.</b> Front and back side by side, with the rest of the batch below.</sub></td>
<td align="center"><sub><b>Output.</b> Page preview, layouts, paper, size limit, watermark and password.</sub></td>
</tr>
</table>

<sub>All screenshots use the built-in Demo Scanner. The cards are generated samples, not real documents.</sub>

## How it works

```mermaid
flowchart LR
    A[Bonjour discovery<br/>_uscan._tcp] --> B[75 dpi preview<br/>scan]
    B --> C[Find cards<br/>Vision]
    C --> D[Scan each card area<br/>at full resolution]
    D --> E[Deskew and cut<br/>at ID-1 size]
    E --> F[Recognise<br/>MRZ · rules · on-device model]
    F --> G[Lay out pages<br/>A4 / US Letter]
    G --> H[PDF · print · share]
```

Only the card areas are scanned at high resolution, so even 600 dpi takes seconds. The pixel density is kept all the way to the PDF, so a card prints at its real 85.6 mm width.

## Getting started

**Requirements:** a Mac with Apple Silicon and macOS 27, Xcode with the macOS 27 SDK (Swift 6.2), and an eSCL/AirScan scanner on the same network. You can also use the Demo Scanner. [`xcbeautify`](https://github.com/cpisciotta/xcbeautify) and [SwiftLint](https://github.com/realm/SwiftLint) are optional; the scripts use them when they are installed.

```sh
git clone https://github.com/chaglr/BeamScan.git
cd BeamScan
./build.command                 # builds and ad-hoc signs "Beam Scan.app" (release)
open "Beam Scan.app"
```

On first launch macOS asks for **Local Network** access. Allow it, or the scanner can't be found. Don't build in an iCloud-synced folder such as `~/Documents`, because the file attributes iCloud adds break code signing.

### Development

```sh
swift test                      # Swift Testing suites
swiftlint                       # lint
swift Tools/check-strings.swift # String Catalogs complete and consistent
Tools/verify.sh                 # all of the above plus an iOS simulator build, one line each
```

### iPhone

The iPhone app (iOS 27+) uses the same SwiftUI code and core library from this repository. Its Xcode/Tuist project lives in a separate repository, `BeamScanIOS`, which expects this checkout next to it in a folder named `KimlikTarayici` (the project's original, Turkish name: "ID scanner").

## Privacy

Beam Scan handles identity documents, so it is built to keep them local.

- Scanning, recognition and PDF creation run entirely on the device. **The app sends no data to the internet.**
- Recognised text is never stored. Temporary files live in a private folder and are cleaned up.
- A saved scanner is checked against its device identity before use. With HTTPS scanners the certificate is remembered, and a changed one is refused.
- Raw scan logging exists only in debug builds and is off by default.

## Project layout

```
Sources/BeamScanCore       Logic only: eSCL client, scanner discovery, deskew and crop,
                           MRZ parsing, document recognition, page layout, PDF composer
Sources/BeamScanKit        The app: State/ (observable models) and Views/ (SwiftUI, Glass/)
  Resources/               String Catalogs (*.xcstrings) and the in-app help per language
Sources/BeamScan           The Mac app's entry point
Tests/BeamScanCoreTests    Swift Testing suites, with scrubbed eSCL fixtures
Tests/BeamScanKitTests     Swift Testing suites for the app state
Tools/                     Verification, string catalog and snapshot scripts
```

The code keeps view, state and logic apart, and uses strict Swift 6 concurrency (`@MainActor` UI, `Sendable` models). Vision work runs on a dedicated actor with its own serial executor.

## License

Beam Scan is released under the [MIT License](LICENSE).
