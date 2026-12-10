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
  <a href="#scanner-compatibility">Scanners</a> ·
  <a href="#troubleshooting">Troubleshooting</a> ·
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

### Your first scan

1. Open the **scanner panel** (the scanner button at the bottom left). Your scanner appears there once it is found. No scanner at hand? Choose **Demo Scanner**.
2. Pick **ID cards**, **Photos** or **Documents** with the tabs at the top.
3. Put the cards face down on the glass, 3–5 mm in from the edges and about 1 cm apart, and press scan. Turn them over in the same places to scan the backs.
4. Check the result, then save, share or print. Print at 100 %: a card should measure 85.6 mm across.

### Development

```sh
swift test                      # Swift Testing suites
swiftlint                       # lint
swift Tools/check-strings.swift # String Catalogs complete and consistent
Tools/verify.sh                 # all of the above plus an iOS simulator build, one line each
```

### iPhone

The iPhone app (iOS 27+) runs the same SwiftUI code and core library from this repository; `Tools/verify.sh` builds both for the iOS Simulator. Its thin Xcode project lives in a separate repository that is not public yet.

## Scanner compatibility

Beam Scan works with scanners that speak **eSCL**, the protocol behind Apple's AirScan. To check yours, run this in Terminal while the scanner is on:

```sh
dns-sd -B _uscan._tcp           # plain HTTP scanners; use _uscans._tcp for HTTPS
```

If your scanner is listed, Beam Scan should find it.

| Scanner | Status |
|---|---|
| HP OfficeJet 5200 series | Tested: glass, feeder, status and ink levels |
| Other AirScan scanners (Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh, Lexmark) | Expected to work through the standard protocol; not yet tested |

Tried Beam Scan with another model? Please [open an issue](https://github.com/chaglr/BeamScan/issues) with the model name and what worked, so it can be added here.

## Troubleshooting

<details>
<summary><b>The scanner is not found</b></summary>

- Make sure the Mac and the scanner are on the same network, and that Beam Scan has **Local Network** access in System Settings › Privacy & Security › Local Network.
- In the scanner panel, choose **By IP Address…** and type the scanner's address. Without a port, the usual ports (80, 443, 8080) are tried; for an encrypted connection, start the address with `https://`.
- Some HP printers switch themselves off after a while. Set **Auto-Off** to **Never** on the printer's web page; the scanner panel shows this setting and links to the page.
</details>

<details>
<summary><b>A card's edge is cut off, or the printed card has the wrong size</b></summary>

- Leave 3–5 mm between the cards and the edge of the glass; many scanners lose a few millimetres there. When Beam Scan sees this, the scanner panel offers **Calibrate…**, which measures the edges your scanner loses.
- Print at 100 % (no "fit to page"). A correctly printed card is 85.6 mm wide.
</details>

<details>
<summary><b>The Documents tab cannot scan from the feeder</b></summary>

Scanners without a document feeder fall back to the glass, one page at a time. Never feed ID cards through a feeder; scan them on the glass.
</details>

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

## Contributing

Issues and pull requests are welcome, especially reports from scanners other than the HP OfficeJet 5200. Before opening a pull request, run `Tools/verify.sh` and make sure every line is clean. Code, comments and docs are in English; user-facing text goes into the String Catalogs in all eight languages.

## License

Beam Scan is released under the [MIT License](LICENSE).
