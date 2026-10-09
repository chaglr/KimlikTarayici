# ID Scanner (Kimlik Tarayici)

A native SwiftUI app for macOS 26+ (Apple Silicon) using the macOS 27 design language (Liquid Glass). It scans the front and back of ID cards on the glass of an HP OfficeJet 5220, finds the card, straightens it, crops it with a 2 mm margin and places it on a single portrait A4 PDF page. Files are never sent to the internet.

The source language of the app is English. Turkish, German, French, Spanish, Italian, Dutch and Polish are translations in the String Catalogs (`Sources/KimlikTarayici/Resources`).

**Window layout**
- **Sidebar:** the cards on the page (thumbnail, "Front ✓ · Back –" status). At the bottom **Add Card** (template menu) and **Templates**. Right-click to change the type or remove a card.
- **Toolbar:** **Scan Next** (⌘T) in the middle; the scanner menu on the left; Save PDF (⌘S), Print (⌘P) and the preview panel toggle on the right. A scanner · dpi · color summary sits under the title.
- **Center:** the front and back of the selected card; scan / from file / rotate / reset buttons below the image. Warnings appear in an orange strip.
- **Right panel:** A4 preview, Scanner (status, address, device, resolution, color) and Page (layout, size, file limit).

**Scanner network status**
- The colored dot in the toolbar refreshes every 4 seconds: green Ready, yellow Busy (scan/copy/print), red Unreachable (asleep or Wi-Fi lost), orange Problem, gray Searching.
- Click the dot for the device name, IP address and the time of the last check. **Open Web Page** opens the printer's own web page; **Reconnect** looks for the address again (if the IP changed).
- While the scanner is unreachable the scan buttons are disabled. The last known address is remembered.
- **Cancel** (Esc) is available during a scan and also cancels the job on the printer. If the scanner does not respond for 20 seconds during a scan, the scan is stopped and a warning is shown.

## How it scans

The app talks to the printer directly over **eSCL / AirScan** (HTTP on the local network); no driver, Image Capture or HP Smart is needed.

1. The scanner is found automatically with Bonjour (`_uscan._tcp`). If it is not found, choose **By IP Address…** in the list and enter the address (e.g. `192.168.1.20`; port 8080 if none is given).
2. A scan first makes a quick 75 dpi preview and finds the card edges.
3. It then scans only the card area (with a 3 mm margin) at the chosen resolution. Even 600 dpi takes only a few seconds.
4. The final image is cropped tightly again. The resolution is kept, so the physical size of the card (mm) is known.

## Usage

1. Put the card on the glass, 3–5 mm away from the edges (the scanner cannot see the outermost ~2 mm of the glass; the app warns if the card touches the edge). A skewed card is fine: it is straightened. Close the lid.
2. Choose **Resolution** and **Color**. 600 dpi with a 2 MB limit gives the best quality/size balance.
3. **Scan Next** (⌘T): the app follows the sequence itself. After the front it says "turn the card over", then "place the next card".
4. After the first scan the app asks **What did you scan?**; pick a template (Personalausweis, Reisepass, Fuehrerschein, Aufenthaltstitel, Gesundheitskarte, Schwerbehindertenausweis). Templates such as Reisepass have no back side.
5. **Several cards:** pick a template from the **Add Card** menu. Each card becomes one row of the page: front on the left, back on the right, cards one below the other. Four ID cards fit at real size; more are scaled down.
6. **Templates…** lets you add or delete your own (name + "has a back"). Names are stored as plain ASCII (umlauts become ae/oe/ue, ß becomes ss) and persist between launches.
7. Cropping: the card is cut with a **2 mm margin** and the rounded corners stay visible. If the result is wrong, press **Reset**, then drag around the card in the image. **Rotate** turns by 90°.
8. In the **A4 Output** panel:
   - **Layout:** *Automatic (by size)*: front | back per row if the cards fit, otherwise one column. *Stacked* or *Side by side (back on the right)* can be forced.
   - **Size:** *Actual size (as scanned)* or *ID card (85.6 mm)*.
   - **File:** *Up to 1 / 2 / 5 MB* or *Unlimited*. The highest JPEG quality below the limit is used; the physical size is kept.
9. **Save A4 PDF…** (⌘S): the file name is suggested from the cards, e.g. `Personalausweis_Fuehrerschein.pdf`. **Print…** (⌘P): the page is always printed at real size.

**From File** also imports JPG, PNG, TIFF, HEIC or PDF (first page, 300 dpi).

## Build

```sh
./build.command
```

Builds the Swift package in release mode (output goes through `xcbeautify` if installed), creates `KimlikTarayici.app` and signs it ad hoc. Do not keep the project in a folder synced by iCloud (e.g. `~/Documents`): the file attributes iCloud adds break code signing.

Tests (Swift Testing):

```sh
swift test
```

Localization check (catalogs complete and consistent with the sources, no Turkish outside the catalogs):

```sh
swift Tools/check-strings.swift
```

## Source layout

- `Sources/KimlikCore`: logic layer. `ESCLClient` (eSCL scanning), `AutoCrop` (card detection), `Deskew` (straightening, 2 mm margin), `PageLayout` (multi-card A4 layout), `PDFComposer` (size limit), `DocumentTemplate` (templates), `ScanImage`.
- `Sources/KimlikTarayici/State`: `AppState` (`@MainActor @Observable`), `TemplateStore` (your own templates), `ScannerDiscovery` (Bonjour), `PagePrinter`, `ImageProcessor` (runs image work off the main actor).
- `Sources/KimlikTarayici/Views`: SwiftUI views.
- `Sources/KimlikTarayici/Resources`: String Catalogs (English keys; Turkish and other languages as translations).
- `Tests/KimlikCoreTests`: layout, cropping, PDF and eSCL tests.
