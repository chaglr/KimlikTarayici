<p align="center">
  <img src="Design/IconLayers/rendered-macos.png" width="128" alt="Beam Scan app icon">
</p>

<h1 align="center">Beam Scan</h1>

<p align="center">
  Scan ID cards, passports, documents and photos from any AirScan scanner on your network,<br>
  and get a clean, true-to-size PDF. Everything stays on your device.
</p>

<p align="center">
  <img alt="macOS 27+" src="https://img.shields.io/badge/macOS-27%2B-black?logo=apple">
  <img alt="iOS 27+" src="https://img.shields.io/badge/iOS-27%2B-black?logo=apple">
  <img alt="Swift 6.2" src="https://img.shields.io/badge/Swift-6.2-F05138?logo=swift&logoColor=white">
  <img alt="SwiftUI and Liquid Glass" src="https://img.shields.io/badge/UI-SwiftUI%20%C2%B7%20Liquid%20Glass-0A84FF">
</p>

---

Beam Scan is a native SwiftUI app for macOS 27+ that talks to network scanners directly over **eSCL / AirScan**. No driver, Image Capture or vendor app is needed. It finds each card on the glass, straightens it, crops it at its real size and lays the cards out on A4 or US Letter pages, ready to save, share or print at 100 %.

It was built and tested against an HP OfficeJet 5200. Most network scanners from Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh and Lexmark speak AirScan as well.

## Features

**Scanning**
- **ID cards and passports.** Scan one card at a time with guidance (front, turn over, back), or put several cards on the glass at once. Backs are matched to fronts by their position.
- **Documents.** Multipage scans from the automatic document feeder (ADF), with reorder, rotate and delete. Single pages can be added from the glass.
- **Photos.** Several prints on the glass are detected, then each one is scanned on its own at high resolution, straightened and saved as JPEG or TIFF.
- **Automatic discovery** over Bonjour (`_uscan._tcp`), or connect by IP address. A live status shows ready, busy, asleep, ink levels, paper jams and an open feeder cover.
- **Demo Scanner** with built-in sample cards, so every step can be tried without hardware.

**Image processing**
- A quick preview finds the card, then only the card area is scanned at the chosen resolution.
- Deskew, tight cropping at the ISO ID-1 size (85.60 × 53.98 mm) with rounded corners, and text-based rotation of upside-down cards.
- Readability checks warn about blur and glare.
- A per-scanner calibration measures how much of each edge the scanner loses.

**Recognition (on device)**
- Reads the machine-readable zone (MRZ) of passports, ID cards and residence permits (TD1, TD2 and TD3) and verifies the check digits.
- Without an MRZ, document-title rules and, when Apple Intelligence is turned on, the on-device Foundation Models framework estimate the document type and country.
- Suggests file names and templates, warns about expired documents, and flags a back that does not match its front.
- Built-in document templates per country. You can add your own.

**Output**
- PDF pages printed at true scale: real size or normalised to the ID card size, with automatic, stacked or side-by-side layouts.
- One PDF or separate files, an optional file-size limit (1, 2 or 5 MB), black and white output and searchable PDFs (OCR) for documents.
- **Redaction** blacks out an area in the image and leaves it out of the PDF's text layer.
- An optional purpose watermark is drawn into the card pixels, and an optional PDF password can be set.
- Save, share or print. A Shortcuts action, *Scan Cards to PDF*, is included.

**Privacy**
- Scanning, recognition and PDF creation run entirely on the device. The app sends no data to the internet.
- Recognised text is never stored. Temporary files live in a private folder and are cleaned up.
- A saved scanner is checked against its device identity before use. With HTTPS scanners the certificate is remembered and a changed certificate is refused.

**Languages:** English, German, French, Spanish, Italian, Dutch, Polish and Turkish.

## Platforms

| Platform | Status |
|---|---|
| macOS 27+ (Apple Silicon) | Main app, built from this repository |
| iOS 27+ (iPhone) | Uses the same SwiftUI code and core library from this repository. The Xcode project lives in a separate repository, `BeamScanIOS`. |

## Building

You need Xcode with the macOS 27 SDK (Swift 6.2). [`xcbeautify`](https://github.com/cpisciotta/xcbeautify) and [SwiftLint](https://github.com/realm/SwiftLint) are optional but used by the scripts.

```sh
./build.command                 # builds and ad-hoc signs KimlikTarayici.app (release)
swift test                      # Swift Testing suites
swiftlint                       # lint
swift Tools/check-strings.swift # String Catalogs complete and consistent
Tools/verify.sh                 # all of the above plus an iOS simulator build, one line each
```

Don't keep the checkout in an iCloud-synced folder such as `~/Documents`. The file attributes iCloud adds break code signing.

On first launch macOS asks for **Local Network** access. Allow it, or the scanner can't be found.

## Project layout

```
Sources/KimlikCore         Logic only: eSCL client, scanner discovery, deskew and crop,
                           MRZ parsing, document recognition, page layout, PDF composer
Sources/KimlikTarayici     The app: State/ (observable models) and Views/ (SwiftUI, Glass/)
  Resources/               String Catalogs (*.xcstrings) and the in-app help per language
Tests/KimlikCoreTests      Swift Testing suites, with scrubbed eSCL fixtures
Tools/                     Verification, string catalog and snapshot scripts
```

The code keeps view, state and logic apart, and uses strict Swift 6 concurrency (`@MainActor` UI, `Sendable` models). Vision work runs on a dedicated actor with its own serial executor.

## Licence

Beam Scan is released under the [MIT License](LICENSE).
