# Glass interface: design rules

The glass interface (`Sources/KimlikTarayici/Views/Glass/`) is the default root view; the classic one stays behind
Settings > General > Interface. Both read the same `AppState`; only the View layer differs.

Principle: **only macOS 27's own elements. Where there is no native element, nothing is drawn.**

## Rules
1. **Native only.** `Picker` with `.tabs`, `.toolbar`, `.buttonStyle(.glass / .glassProminent)`, `Menu(primaryAction:)`,
   `.inspector`, `Form`, `Gauge`, `ContentUnavailableView`, `PDFView`, `.glassEffect`, `GlassEffectContainer`,
   `.sheet`, `ProgressView`, SF Symbols. No hand-drawn shapes, dashed lines, badges, beams, custom shadows, custom
   colours, custom button or menu styles. Layout maths (`PairGridFit`) is not drawing and stays. Motion is the
   system's too: the cards found on the glass slide to their places in the grid (`matchedGeometryEffect`, the rest
   fades, nothing blurs; the values a wheel (type switch, dpi) has not chosen stand still behind a light frost, at the owner's request), and a back just scanned turns over onto its card once (`rotation3DEffect`, 0.4 s). The one beam allowed is the
   scan's light band: while the scanner reads the glass (the scanning phase only, never a feeder scan), a soft band of the accent fading to
   clear on both edges moves down the pane with the progress, nothing else drawn. With Reduce Motion everything changes
   at once and the band is not shown.
2. **Clear glass.** The work pane is `.glassEffect(.clear, in: rect 24)` in dark mode and `.regular` in light mode,
   where clear glass vanishes on the light window and a white page with it; controls side by side share a
   `GlassEffectContainer`. No lines or dividers; glass is the edge.
3. **One frame for three types.** ID Cards, Photos and Documents share `GlassScaffold`: pane, bottom bar, sheet. Changing
   the type has no transition; only the pane's content and the buttons' titles change.
4. **Type switch.** Three symbols in the toolbar's principal slot, sharing the resolution wheel's mechanics. On the
   Mac all three stay in place and the clear glass lens slides to the chosen one (owner, 2026-11-09: a centred wheel
   left an empty end slot and hid the third kind); the symbol under the lens scales up. On the iPhone it is a wheel:
   symbols snap under a fixed lens and fade at both ends. No accent colours. Taps choose an item; only a finger or
   tap commits a choice when scrolling settles. Every change of kind slides, also from the menu or Cmd-1/2/3. Reduce
   Motion disables scaling and animated sliding. The selection reads the live mode (Single and Batch both mean ID
   Cards). Accessibility reads one slider named "Type" over the whole switch, its value the kind; the keyboard uses
   Cmd-1/2/3 (not Tab: macOS kept giving it the first focus and its ring). On the Mac each symbol has its short name
   under it (`ScanMode.shortTitle`). iPhone slots are at least 44 pt and have their own regular glass
   capsule. On the Mac it draws its own regular glass track too: the toolbar's shared capsule (hidden for this item) sat 1.5 pt
   off and cut the lens.
5. **Toolbar.** Type switch (principal) and Share (trailing). No mini/normal switch: the window is resized by hand. Placement is
   the system's. The iPhone has no app menu, so its Share slot is a single More menu: Share, Clear All…, Settings and
   Help, the last two opening as sheets.
6. **Grid.** 8 pt unit, 24 pt margin, step buttons as wide as the scan capsule (192 pt) on the Mac, 168 pt on iPhone. The scan capsule's three symbols are each centred in a third, so the scan symbol is on the axis; a card's number and type chip centre together under the pair. Everything under the pane sits on the window's vertical
   axis; two buttons of one step are equally wide. Cards, photos and pages sit in a centred grid of equal tiles
   (`PairGridFit`); when two column counts give the same tile size, the one with fewer rows wins. Pages may grow larger
   than photos so their text stays readable.
7. **Bottom bar.** `safeAreaBar(edge: .bottom)`, one row: the connection and colour/resolution on the left half, the
   step's buttons exactly on the axis, Apple Intelligence on the right half. Under 560 pt of window width it wraps to two
   rows. The bar spans the window under both the pane and an open side column, so opening a column on the Mac moves
   none of its buttons (rule 17). The step row
   keeps one height in every step. One layout in all three tabs: where a step shows the scan capsule, it is the left
   control (or alone on the axis), and the step's text buttons sit to its right.
8. **Steps.** At most two buttons, the main one on the right and prominent (the scan capsule stays on the left, rule 7). Scanning and delivering are separate steps.
   ID: ready, finding, scanning, flip or mismatch, done (the batch logic: the count is found, backs are paired in
   order, one PDF by default; the flip step's buttons are "Skip Backs" and "Scan Backs", the done step's "New Scan" and
   "Save PDF"). Photos: ready, finding, scanning, done. Documents: ready, scanning, done. While a scan runs the step's one
   button is the way out with the progress in the primary colour, only its `xmark` quiet: the percentage beside a thin
   system `ProgressView`, then a spinner with what is being processed ("Processing backs").
   "Clear All…" (confirmed, not undoable) is in the File menu on the Mac (no keyboard shortcut, since it cannot be
   undone) and in the More menu on the iPhone; ID Cards' new-scan button and Documents' Add Pages offer it in their
   menus too. Photos' Save Photos stays a plain prominent button, since a button with a menu loses the tint.
9. **Source.** The scan button is a round symbol button (its title is the tooltip), with From File as a round button
   beside it. While scanning is the step's main action its symbol is in the accent, the one tinted thing of the step.
   Dropping files on the window stays; the window's own drop overlay says so, the empty state does not.
10. **Scanned content.** `Image` with the system's corner clipping (a card its own scaled corner, a page a paper's small
    one); the empty state is `ContentUnavailableView` or `ProgressView`. The empty state's title is the short
    instruction in `.primary`, not the tab's name, and it has no action of its own besides "Try the Demo Scanner" (From File is the
    round button, rule 9). While the full scan runs, the cards the preview found stand where they lie on the glass, each
    numbered in its bottom-right corner, inside the card, with its digit on a small glass circle (the card focus's strip
    the same); the scanner lid's white is never shown. The flip step keeps "Turn the cards over in the same place and
    order." on screen in a glass chip at the top of the pane, until the backs are scanned; the cards start below the
    chip's measured height, so a chip wrapped to two lines in a long language never covers them. A side not scanned yet is the
    system's quiet fill with the card's own corner and its name in `.secondary`; "Card N" under a pair is `.secondary`
    too, close under the cards.
11. **Output.** Save and Print live in the output sheet (the one exception is saving again, below): a `PDFView` of the file that will be written, and a
    `Form` (ID Cards: save as one PDF or separate files, paper, file size, watermark, black and white, PDF password,
    with the layout chosen from page previews in a full-width row under the preview and the form, each a plain glass
    button, the chosen one with its title in the accent and a checkmark, no page count; Photos: format; Documents:
    searchable PDF, black and white, PDF password). For ID Cards the file size, watermark, black and white and
    password sit in a collapsed "Options" group, so the form is as tall as the smaller page preview and the sheet fits
    a 620 pt window. The name fields sit under a "File Name" header that shows the name they make. The `PDFView`
    shows the system's page shadow, so a white page keeps its edge on light glass. Print is for cards only.
    After the first save of a session (ID Cards), Save PDF saves again as the last save did (one PDF or separate
    files, the settings as they are) into the last folder, without the sheet; its tooltip names the folder, and the
    sheet is "Save PDF…" in the button's context menu (a menu button would lose the tint, rule 8) and Cmd-S. A file
    already there is never replaced: the new one takes the next number (`_2`, `_3`). The last name is kept in memory
    only and only for the same cards; other cards get their own name. The sandbox grants a folder only through a
    folder panel: after separate files the save is one click and the notice says where; after one PDF the system
    granted only that file, so the first save again asks once for the folder (opening in the last one), writes
    there, and every later save is one click.
12. **Scanner.** The main screen shows the connection as one coloured symbol. It opens a floating glass column on the same
    surface as the pane (`safeAreaInset` + `.glassEffect`, no panel of its own, no seam), short enough to need no
    scrolling: a one-line header (symbol, "Scanner", state, three icon actions in one `ControlGroup`), drawn as a plain inset
    without the bar's band; the device picker (the device's name appears only there), its address in one quiet line
    with "Calibrate…" as a small button at its end while the scanner suggests it, the scan settings (colour segmented, resolution, mode, and a row for brightness and
    contrast that opens a popover with the sliders and Reset), the ink as round gauges, and the power folded away.
    Attention only appears when there is something.
13. **Type and colour.** System semantic text styles and `.primary / .secondary / .tertiary` only; no `.white`, no
    fixed `Color`, no heavy weights in body text. The accent is the system's; status colours are system colours.
14. **Text.** Every user-visible string is in `Localizable.xcstrings` in all eight languages (`generatesSymbol: false`).

15. **Scan settings per page kind.** Resolution, colour and scan mode are kept per ID Cards (300 dpi, colour, automatic),
    Photos (600 dpi, colour, photo) and Documents (300 dpi, grey, document). Colour, scan and resolution are one control group (one glass capsule, like the type switch); From File is the separate round button of rule 9. Colour is one symbol button (palette in
    colour, half-filled circle in grey); resolution is a button saying "300 dpi" (medium weight, monospaced digits)
    that opens the system's sliding tabs.
16. **Tooltips.** Every symbol-only control has its name as the tooltip.
17. **Columns.** The scanner column opens on the left, from the status button at the left edge; Apple Intelligence on
    the right, from its button at the right edge. Only one is open at a time. A column sits beside the pane and ends
    where the pane ends; the bottom bar stays under both. The Apple Intelligence column shows what each step did and
    found, never engines or timings (those are in Settings > Intelligence under "Last Recognition"); a failed step says
    why ("Type not recognized", "MRZ not valid", "Took too long") in `.secondary` with an orange warning symbol, and the ready line is `.primary`.
18. **Card focus.** Clicking an ID card zooms it out of the grid (`matchedGeometryEffect`; the zoom navigation transition
    does not exist on macOS): front and back as large as the pane allows, the other cards in a row at the bottom. Clicking
    a side shows it alone, clicking again shows both. Round rotate, delete (undoable; the focus moves to the next card) and close buttons at the top right, in two
    groups with a wider gap between them: what edits the card (rotate, swap, crop, redact), then the ways out (delete,
    close; on the iPhone the More menu ends the first group and close stands alone) (on the iPhone rotate, swap back and delete share one More menu so the row fits 402 pt); a side shown alone also gets crop on both platforms, which opens
    `SideCornerEditor` on both platforms: the uncropped scan with four corners to drag onto the document's corners, and
    Cancel and Done under the card instead of a hint line (undoable; the cut takes out tilt and perspective and sets the
    measured card size), and Redact (`eye.slash`), the same editor where each
    drawn box is burned in black (undoable, the editor stays open for the next box, Reset cannot bring it back). Both editors clip the side to the card's own corner, so it does not jump when one opens. While either is on, one line under the card says what to drag (where the caption was; on the iPhone until a
    rectangle is drawn and its buttons take that place). A
    "Swap Back With…" menu (button menu style) re-pairs the backs on both platforms. Document pages and photos get
    Crop… in their tile menus, after Rotate 90°: the same editor in a sheet (`CornerCropSheet`) on the scan they were cut
    from; a crop keeps the quarter turns made before it. Escape steps back one level,
    the arrow keys move between cards. The step's buttons stay as they are. Each column has its name pinned at the top.
    The scanner column's pinned name is its existing one-line header (symbol, "Scanner", state, actions), not an extra
    title line, so it still fits without scrolling (rule 12).

19. **First run.** The guide is one page, like Apple's "What's New": the title, four rows (a tinted symbol, a headline
    and a `.secondary` sentence) and one prominent Continue button, full width at the bottom (Return and Escape close
    it). The Mac sheet is as tall as its rows; on the iPhone the rows scroll and Continue stays at the bottom.

## Not yet
- A mini mode: the window can be made small by hand, which drops the tab titles and wraps the bottom bar.

## Known limits
- The split scan button is the system's menu with a primary action; it sizes itself to its title, so it can differ from
  a plain step button by a few points.
- The toolbar places its items itself, so the top band is not an exact mirror.
- iOS has no native rectangle picker, so `SideRectEditor` is the one place an editor draws: the dimmed outside and tinted
  frame while cropping, the black box that previews a redaction. VoiceOver shapes the rectangle with the Mac's keyboard
  crop steps as actions.
- No native control places four free corners, so `SideCornerEditor` (Mac and iPhone) draws too: the dimmed outside, a
  tinted line joining the corners and a round handle on each corner. Each handle is named, says its place as a share of
  the scan, and moves in 1 % steps as accessibility actions.
- The calibration sheet draws where the card goes (`CalibrationGuide`, owner's request 2026-11-09), the second place
  the app draws: the glass seen from the front (A4 landscape, no edge labels), the card at ID-1 size standing upright
  in the step's corner in the accent, the scanner's mark (`square.on.square`) on the frame by the marked corner, and
  in the second step the previous place in the quiet fill with `arrow.up.left` between. Steps are named by the mark,
  never by sides or the hinge, which differ between printers: "Marked Corner" (the scan's top-left), then "Opposite
  Corner". The picture follows the owner's HP OfficeJet 5220 (mark at the front right). One accessibility label each.
