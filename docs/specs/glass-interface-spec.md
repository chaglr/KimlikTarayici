# Glass interface: design rules

The glass interface (`Sources/KimlikTarayici/Views/Glass/`) is the default root view; the classic one stays behind
Settings > General > Interface. Both read the same `AppState`; only the View layer differs.

Principle: **only macOS 27's own elements. Where there is no native element, nothing is drawn.**

## Rules
1. **Native only.** `Picker` with `.tabs`, `.toolbar`, `.buttonStyle(.glass / .glassProminent)`, `Menu(primaryAction:)`,
   `.inspector`, `Form`, `Gauge`, `ContentUnavailableView`, `PDFView`, `.glassEffect`, `GlassEffectContainer`,
   `.sheet`, `ProgressView`, SF Symbols. No hand-drawn shapes, dashed lines, badges, beams, custom shadows, custom
   colours, custom button or menu styles. Layout maths (`PairGridFit`) is not drawing and stays.
2. **Clear glass.** The work pane is `.glassEffect(.clear, in: rect 24)`; controls side by side share a
   `GlassEffectContainer`. No lines or dividers; glass is the edge.
3. **One frame for three types.** ID Cards, Photos and Documents share `GlassScaffold`: pane, bottom bar, sheet. Changing
   the type has no transition; only the pane's content and the buttons' titles change.
4. **Type switch.** System tabs picker in the toolbar's principal slot, all three types visible. Icons only (the system's default for the tabs);
   the titles are the accessibility labels.
5. **Toolbar.** Tabs (principal) and Share (trailing). No mini/normal switch: the window is resized by hand. Placement is
   the system's. The iPhone has no app menu, so its Share slot is a single More menu: Share, Settings and Help, the last
   two opening as sheets.
6. **Grid.** 8 pt unit, 24 pt margin, step buttons 176 pt wide. Everything under the pane sits on the window's vertical
   axis; two buttons of one step are equally wide. Cards, photos and pages sit in a centred grid of equal tiles
   (`PairGridFit`); when two column counts give the same tile size, the one with fewer rows wins. Pages may grow larger
   than photos so their text stays readable.
7. **Bottom bar.** `safeAreaBar(edge: .bottom)`, one row: the connection and colour/resolution on the left half, the
   step's buttons exactly on the axis, Apple Intelligence on the right half. Under 560 pt of pane width it wraps to two
   rows; at 860 pt that happens while a side column is open (the pane is then about 470 pt wide, measured from a
   screenshot). The step row
   keeps one height in every step. One layout in all three tabs: where a step shows the scan capsule, it is the left
   control (or alone on the axis), and the step's text buttons sit to its right.
8. **Steps.** At most two buttons, the main one on the right and prominent (the scan capsule stays on the left, rule 7). Scanning and delivering are separate steps.
   ID: ready, finding, scanning, flip or mismatch, done (the batch logic: the count is found, backs are paired in
   order, one PDF by default). Photos: ready, finding, scanning, done. Documents: ready, scanning, done.
   Every type's done step offers "Clear All…" (confirmed, not undoable) in a step button's menu: ID Cards on the
   new-scan button, Photos on Save Photos, Documents in Add Pages. It is the only way on iOS; on the Mac the File menu
   has it too, without a keyboard shortcut, since it cannot be undone.
9. **Source.** The scan button is a round symbol button (its title is the tooltip), with From File as a round button
   beside it. Dropping files on the window stays.
10. **Scanned content.** `Image` with the system's corner clipping (a card its own scaled corner, a page a paper's small
    one); the empty state is `ContentUnavailableView` or `ProgressView`. The empty state's title is the short
    instruction, not the tab's name, and it has no action of its own besides "Try the Demo Scanner" (From File is the
    round button, rule 9). While the full scan runs, the cards the preview found stand where they lie on the glass, numbered
    with `N.circle.fill`; the scanner lid's white is never shown.
11. **Output.** Save and Print live only in the output sheet: a `PDFView` of the file that will be written, and a
    `Form` (ID Cards: save as one PDF or separate files, paper, file size, watermark, black and white, PDF password,
    with the layout chosen from page previews in a full-width row under the preview and the form, each a glass button
    tinted while chosen; Photos: format; Documents: searchable PDF, black and
    white, PDF password). Print is for cards only.
12. **Scanner.** The main screen shows the connection as one coloured symbol. It opens a floating glass column on the same
    surface as the pane (`safeAreaInset` + `.glassEffect`, no panel of its own, no seam), short enough to need no
    scrolling: a one-line header (symbol, name, state, three icon actions in one `ControlGroup`), the device with its
    address in one quiet line, the scan settings (colour segmented, resolution, mode, and a row for brightness and
    contrast that opens a popover with the sliders and Reset), the ink as round gauges, and the power folded away.
    Attention only appears when there is something.
13. **Type and colour.** System semantic text styles and `.primary / .secondary / .tertiary` only; no `.white`, no
    fixed `Color`, no heavy weights in body text. The accent is the system's; status colours are system colours.
14. **Text.** Every user-visible string is in `Localizable.xcstrings` in all eight languages (`generatesSymbol: false`).

15. **Scan settings per page kind.** Resolution, colour and scan mode are kept per ID Cards (300 dpi, colour, automatic),
    Photos (600 dpi, colour, photo) and Documents (300 dpi, grey, document). Colour, scan and resolution are one control group (one glass capsule, like the type tabs); From File is the separate round button of rule 9. Colour is one symbol button (palette in
    colour, half-filled circle in grey); resolution is a button saying "300 dpi" that opens the system's sliding tabs.
16. **Tooltips.** Every symbol-only control has its name as the tooltip.
17. **Columns.** The scanner column opens on the left, from the status button at the left edge; Apple Intelligence on
    the right, from its button at the right edge. Only one is open at a time.
18. **Card focus.** Clicking an ID card zooms it out of the grid (`matchedGeometryEffect`; the zoom navigation transition
    does not exist on macOS): front and back as large as the pane allows, the other cards in a row at the bottom. Clicking
    a side shows it alone, clicking again shows both. Round rotate, delete (undoable; the focus moves to the next card) and close buttons at the top right (on the iPhone rotate, swap back and delete share one More menu so the row fits 402 pt); a side shown alone also gets crop on both platforms, which opens the
    classic crop editor on it on the Mac and `SideRectEditor` on the iPhone (undoable, the crop sets the measured card size), and Redact, the same editor where each
    drawn box is burned in black (undoable, the editor stays open for the next box, Reset cannot bring it back). While either is on, one line under the card says what to drag (where the caption was; on the iPhone until a
    rectangle is drawn and its buttons take that place). A
    "Swap Back With…" menu (button menu style) re-pairs the backs on both platforms. Escape steps back one level,
    the arrow keys move between cards. The step's buttons stay as they are. Each column has its name pinned at the top.
    The scanner column's pinned name is its existing one-line header (symbol, device, state, actions), not an extra
    title line, so it still fits without scrolling (rule 12).

## Not yet
- A mini mode: the window can be made small by hand, which drops the tab titles and wraps the bottom bar.

## Known limits
- The split scan button is the system's menu with a primary action; it sizes itself to its title, so it can differ from
  a plain step button by a few points.
- The toolbar places its items itself, so the top band is not an exact mirror.
- iOS has no native rectangle picker, so `SideRectEditor` is the one place an editor draws: the dimmed outside and tinted
  frame while cropping, the black box that previews a redaction. VoiceOver shapes the rectangle with the Mac's keyboard
  crop steps as actions.
