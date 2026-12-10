# Beam Scan – Help

Beam Scan scans ID cards, passports, old photos and multipage documents using an AirScan (eSCL) scanner on your network. It automatically detects and straightens cards, then saves or prints them at actual size as an A4 PDF. Everything happens on your Mac; no data is sent elsewhere.

## Getting started

- Your Mac and scanner must be on the same network. Most network models from Canon, Epson, Brother, HP, Xerox, Kyocera, Ricoh and Lexmark support AirScan.
- On first launch, macOS asks for **Local Network** access. Choose **Allow**. You can enable access later in System Settings › Privacy & Security › Local Network.
- The scanner is found automatically, and its name and status appear at the top left. If it is not found, use **By IP Address…** in Settings › Scanner › Device. If you omit the port, the usual ports (80, 443, 8080) are tried. For an encrypted connection, prefix the address with `https://`.

### On iPhone

- Allow **Local Network** access when asked. You can turn it on later in Settings › Privacy & Security › Local Network.
- **Settings** and **Beam Scan Help** are in the **More** menu at the top right, together with **Share…**. The app's language is set in the Settings app, on Beam Scan's page.
- Change the type with the tabs at the top or by swiping across the middle of the screen. The keyboard shortcuts in this help are for the Mac.
- Recognition and PDF creation happen on the iPhone. If you leave the app during a scan, the scan is canceled; scan again when you are back.

### Demo Scanner

No scanner at hand? Choose **Demo Scanner** as the device in the scanner panel. It returns sample cards built into the app, so every step can be tried without hardware. If no scanner has been found after about ten seconds, **Try the Demo Scanner** appears in the scanner panel and on the empty screen.

## Scan modes

Choose a mode from the top bar or the **Scan** menu.

### Single (⌘1)

Scans cards one at a time with step-by-step guidance.

1. Place the card on the glass, 3–5 mm in from the edges.
2. Click **Scan Next** (⌘T). A quick preview first locates the card, then only the card's area is scanned at your chosen resolution.
3. If the card has a back, turn it over and press ⌘T again.
4. Add the next card with **New Card** (⌘N).

If several cards are detected on the glass, the app suggests scanning them in **Batch** mode.

### Batch (⌘2)

Scans several cards in one pass.

1. Place the cards on the glass with at least 1 cm between them, then click **Scan Fronts**.
2. Turn cards with backs over in the same positions and click **Scan Backs**. Backs are matched to fronts by their positions on the glass.
3. Choose how to save: **One PDF** (all cards on A4 pages) or **Separate pages** (a separate file for each card). You can change this later with **How to Save?**.

### Photos (⌘3)

For archiving old photos at the highest resolution (1200 dpi on this scanner).

1. Place one or more photos on the glass, leaving space between them.
2. Click **Scan Photos**. Each photo is detected in the preview, then scanned individually in color using photo mode.
3. Photos are automatically straightened and cropped. You can rotate them by 90° or remove them from the list if needed.
4. Choose a folder with **Save Photos…**. Each photo is saved at full resolution as JPEG (95% quality) or TIFF, named `Photo_date_n`. Existing files in the folder are not overwritten.

If no photo is found, the entire glass is scanned at 600 dpi. High-resolution scans can take several minutes.

### Documents (⌘4)

Scans multipage A4 documents with scanners that have an automatic document feeder (ADF).

1. Load the paper face up in the feeder and click **Scan Documents**.
2. You can reorder, rotate or delete pages. Use **Add pages** to start another feeder pass, or **Scan Glass Page** to add a single page from the glass.
3. **Save PDF** combines all pages at actual size into one PDF.

The app reports an empty feeder, a paper jam or an open feeder cover. Do not feed ID cards through the feeder; scan them on the glass.

## Cards and cropping

- Cards are automatically straightened even if slightly tilted on the glass. Upside-down cards are rotated based on the text.
- The list on the left shows each card's name, document type and scanned sides. Right-click a card to change its type or remove it.
- Use ⌘+ / ⌘− to zoom, and ⌘0 to fit the image or show it at actual size.
- To crop manually, hold ⌥ and drag over the card. You can also adjust the crop area using the keyboard and VoiceOver. Return applies the crop; Escape cancels it. The manually cropped area is treated as the card itself, and its print size is calculated accordingly.
- Use **Rotate** to rotate each side separately by 90°.
- Pinch or hold ⌘ while scrolling to zoom; double-click to enlarge.

## Document recognition (Apple Intelligence)

The app identifies each card on your Mac; nothing is sent elsewhere.

- It reads the machine-readable zones (MRZ) on passports, ID cards and residence permits. TD1, TD2 and TD3 formats and long document numbers are supported. Check digits are verified.
- If there is no MRZ (for example, on a driving licence), the on-device language model estimates the document type and country when Apple Intelligence is enabled.
- The document type appears beside each card, and a file name such as **2026-10-09_ID-Card** is suggested when saving. You can change the name in the save dialog.
- In batch scans, a warning appears if a back is identified as a different document type from its front.
- Recognized text is not stored. Only the document type and country are kept in memory while the app is open.

## Apple Intelligence

In Settings › **Intelligence**, the availability line shows whether Apple Intelligence is ready, turned off in System Settings, unavailable on this Mac or still downloading its model. When it is turned off, **Open System Settings** opens the system settings.

- **Recognize documents:** Identifies document types and checks paired sides using on-device OCR and rules. Turning it off also stops model use, file-name suggestions, automatic templates and expiry warnings.
- **Use Apple Intelligence:** First checks MRZ and document-title rules, then uses the on-device model only if those rules cannot identify the type, with a 4-second limit. This switch is disabled when document recognition is off.
- **Suggest file names:** Suggests file names from the recognized type using on-device rules.
- **Select templates automatically:** Sets a matching template using on-device rules until you choose one yourself.
- **Warn about expired documents:** Checks the MRZ expiry date using on-device rules and warns if the document has expired.

All five switches are on by default. Everything stays on this Mac; recognized text is never saved.

## Page and save settings

The panel on the right (⌥⌘I) shows the A4 preview and output settings.

- **Layout:** Automatic (by size), Stacked (two columns) or Side by side (back on the right). The stacked layout fits four cards with fronts and backs on one A4 page.
- **Size:** Actual size (as scanned) or ID card (85.6 mm). The latter always prints the card at its official size.
- **Extra cards:** Continue on next page or Shrink (one page).
- **File:** PDF size limit: 1, 2 or 5 MB, or Unlimited (best quality). Useful for email or web forms.
- **Save as PDF…** (⌘S) and **Print…** (⌘P) always use 100% scale. The printed card should be 85.6 mm long.

## Settings (⌘,)

- **General:** App language (Turkish, English, German, French, Spanish, Italian, Dutch, Polish). Language changes take effect after restarting.
- **Scanner:**
  - Device selection and IP address.
  - Resolution and color.
  - **Scan Mode:** Automatic, Photo or Text and graphics. Photo mode keeps the portrait and colors closest to the original.
  - **Brightness** and **Contrast**, if supported by the scanner, plus a reset button.
- **Output:** The page and file settings described above.
- **Templates:** Built-in document types for the chosen **Document Country** (for example ID Card, Passport, Driver's License, Residence Permit, Health Card) and your own templates. A template determines whether a document has a back. Confirmation is required before deleting your own templates.

## Scanner status

The top bar shows the scanner's status: Ready, Busy, Unreachable or Problem. Click the status for details.

- Ink or toner levels.
- Sleep status. A sleeping scanner wakes when you start scanning.
- Conditions requiring attention: low ink, missing cartridge, empty paper tray or paper jam, open feeder cover and similar issues.
- Power settings on HP printers. The app shows if the printer turns itself off after being idle for a while. Set Auto-Off to **Never** on the printer's settings page to keep the scanner reachable.
- The **Open Web Page** button opens the scanner's own settings page.

If the saved scanner is asleep or off, it remains listed as **Saved Scanner (Offline)**. The app reconnects automatically when it turns on again. When the scanner becomes ready after being unreachable for at least 30 seconds, the app reports this in the status line and, if running in the background, through a macOS notification.

## Keyboard shortcuts

| Shortcut | Action |
|---|---|
| ⌘T | Start the next scan |
| ⌘. | Cancel scanning |
| ⌘N | New card |
| ⌘S | Save as PDF |
| ⌘P | Print |
| ⌘1 / ⌘2 / ⌘3 / ⌘4 | Single / Batch / Photos / Documents |
| ⌥⌘I | Show/hide the preview panel |
| ⌘+ / ⌘− / ⌘0 | Zoom in / Zoom out / Fit |
| ⌘, | Settings |

## Privacy and security

- Scanning, recognition and PDF creation happen entirely on your Mac. The app sends no data to the internet.
- Temporary files are kept in an app-specific folder and cleaned up automatically.
- Before use, the saved scanner's address is verified against its device identity (UUID and model). Another device on the network cannot take the saved scanner's place.
- For encrypted (HTTPS) scanners, the certificate is saved on the first connection. If it later changes, the connection is rejected.

## Troubleshooting

- **"Unreachable":** The scanner may be off or asleep (press its power button), or its Wi-Fi connection may have dropped. Check that Local Network access is enabled.
- **No card found:** Place the card 3–5 mm in from the edges and close the lid. Dark edges in the preview indicate that the lid is open.
- **Card touches the edge of the glass:** Move the card slightly inward and scan again, otherwise its edge may be cut off.
- **Card prints at the wrong size:** In the print dialog, make sure the scale is 100% and "Scale to Fit" is off.
- **Scanning takes a long time:** High-resolution and photo scans can take minutes. If scanning makes no progress, the app stops it after a while; you can also cancel with ⌘..
- **No notifications:** Allow notifications in System Settings › Notifications › Beam Scan.
