# Symmetry round 2: type wheel, sheet buttons, header alignment

The working tree on `main` holds a large uncommitted change set from the owner's design round. Build on it: never
revert, reformat or "clean up" changes you did not make, and do not commit. Shared UI lives in
`Sources/KimlikTarayici/Views/Glass/`; platform differences use `#if os(iOS)` / `#if os(macOS)`. All rules in
`docs/specs/glass-interface-spec.md` stay binding.

## Problem

A measuring pass on the iPhone app (iPhone Duo simulator, 3x, Turkish) found that the type wheel in the toolbar never
shows the selected type, that a tap on a wheel item scrolls the wheel without choosing it, that sheet buttons cut their
titles, and a few alignments that are off by more than 1 pt. The simulator gives the app a content area of 0-382 pt
inside a 466 pt window (the device keeps about 84 pt on the right), so the pane is 24-358 pt and its axis is 190.8 pt.
The Mac was not measured in this round: wherever a fix touches shared code and the Mac value was already right, scope
it with `#if os(iOS)`.

## Constraints

- No new Swift files (a new file must also be added to the git-ignored Xcode project used by `Tools/verify.sh`).
- No new user-visible strings. If one is unavoidable, add it with `python3 Tools/add-string.py` in all nine languages.
- No fixed offsets that only hold for one font size or one device. Use structure (equal frames, shared constants,
  measured geometry that is exactly zero where nothing is wrong).
- No Turkish text anywhere in the repo (`Tools/check-strings.swift` fails on it).
- Keep View, State and Logic separate; any new logic gets a Swift Testing test.

## Requirements

### 1. Wheel: a tap chooses the item (both wheels)

- Today a tap on a neighbour runs an animated `ScrollViewReader.scrollTo`, but `scrollPosition(id:)` (`centred`) never
  becomes the tapped value and the phase may not pass through `.idle`, so `commit()` re-commits the old value. The
  wheel stops on Photos or Documents while the mode stays ID Cards, and the ID symbol stays `.primary`.
  `GlassTypeSwitch.swift:72-80` and `:95-99`, in the shared `GlassWheel`, so the dpi chooser has the same bug.
- Fix it once in `GlassWheel`: after a tap, the tapped value becomes `centred` and is committed through `selection`
  when the scroll settles (or at once if no scroll happens). A drag keeps committing as it does now.
- Both wheels still animate the scroll (0.3 s, none with Reduce Motion). Watch the trap: `onChange(of: selection)`
  runs an unanimated `scrollTo`, which must not cut the tap's animation.
- The dpi chooser still closes 0.5 s after its choice. The VoiceOver picker (`accessibilityRepresentation`) and the
  wheel always show the same value as `AppState.scanMode`.

### 2. Wheel: the selected item is visible under the lens

- On the iPhone the type wheel's lens shows an opaque white blob (light) or an empty dark one (dark) on every screen;
  the selected symbol is never visible. Hypothesis: the `.clear` lens (`GlassTypeSwitch.swift:110-115`) is glass drawn
  inside the type switch's own standalone `.regular` capsule (`:27`, no `GlassEffectContainer`), so it samples what is
  behind the capsule, not the symbols. The dpi wheel shows its number under the same lens; it lives inside a
  `GlassEffectContainer` (`GlassScaffold.swift:110`) and a `.regular.interactive()` capsule (`:247`).
- In the dpi wheel the selected "600" is blurred and greyed under the lens, the hardest number to read, with small dark
  notches at the lens's top and bottom centre.
- Requirement: in both wheels the centred item is clearly legible (`.primary`, sharp, not greyed) inside the lens, in
  light and dark mode. Rule 4 keeps the lens over the items; do not move it behind them. The iPhone type switch keeps
  its own regular glass capsule (rule 4).

### 3. Type wheel centred on the pane axis (iPhone)

- The capsule spans 128.3-273.3 pt, centre 200.8 pt, 10 pt right of the pane axis (190.8 pt). The lens is centred in
  the capsule. Cause: the principal toolbar item centres between the window's leading edge and the More button
  (0-402 pt), not on the app's content area. `GlassRootView.swift:27-28`.
- On a normal iPhone the content area and the toolbar have the same width, so the correction must come from measured
  geometry (the content area's centre versus the switch's own centre in the same coordinate space) and be exactly zero
  there. Do not add toolbar items to balance the bar (rule 5). If no geometry-based correction is possible, leave the
  code and say so.

### 4. Sheet buttons never truncate

- `GlassOutputSheet.swift:216-219`: on the phone the row gives all buttons equal width (`.buttonSizing(.flexible)`) with
  `.lineLimit(1)`. `ViewThatFits` measures the row's summed ideal width, but equal widths then need three times the
  widest title. In Turkish the ID save sheet's three 103 pt buttons cut "Save PDF" to its first word plus an ellipsis,
  and the Photos save sheet cuts "Save Photos..." the same way.
- Requirement: the buttons share one row with equal widths only when every title fits on one line at that equal width;
  otherwise they stack full width (the existing `VStack` branch). Equal widths stay in both layouts.

### 5. Step button keeps one height

- Photos done: the main step button ("Save Photos...", a 176 pt `GlassStepButton`, `GlassPhotosFlow.swift:55`,
  `GlassScaffold.swift:203` and `:295`) wraps to two lines in Turkish and is 72 pt tall against 50 pt in every other
  step. Rule 7: the step row keeps one height in every step.
- Requirement: a title first shrinks on one line (the existing `minimumScaleFactor(0.7)`), and only wraps when it still
  does not fit; the button's height does not change between steps for titles that fit on one line after shrinking.

### 6. ID save sheet: sections and options visible

- In the ID save sheet (iPhone) the second form section is cut flat by the button row, losing its rounded corners, and
  the Options row is hidden. In the Photos save sheet the third thumbnail is cut hard at its cell's edge, with a large
  empty band above the buttons.
- Requirement: the form scrolls under the buttons with its sections intact (the buttons pinned at the bottom, e.g. as a
  bottom safe-area inset or bar), so the last section keeps its corners and can be scrolled into view; Photos
  thumbnails are not clipped by the cell.

### 7. Scanner sheet header reaches the form's trailing edge (iPhone)

- The header actions end at 366 pt while the form sections end at 382 pt (16 pt short). The leading edge already
  matches (24 pt). Cause: the header is padded by `GlassMetrics.formInset` on both sides inside the safe area, while the
  grouped `Form` on the phone lets its rows run to the safe-area edge on the trailing side. `GlassScannerPanel.swift:32`.
- Requirement: on iOS the header's leading and trailing edges line up with the sections' edges within 1 pt. Keep the
  Mac value.

### 8. Scanner and Apple Intelligence header titles start at the same x

- The scanner header title starts at 66.8 pt, Apple Intelligence's at 61.3 pt, because the header symbols are 30.7 pt
  and 25.3 pt wide at the same height (`GlassScannerPanel.swift` header, `GlassIntelligencePanel.swift:57`).
- Requirement: both header symbols sit in one shared frame width (the wider symbol's, symbol centred, one shared
  constant), so both titles start at the same x on both platforms.

### 9. Scanner sheet device row

- "demo.beamscan.i..." is truncated and squeezed next to "Calibrate...". Requirement: when the address and the button do
  not fit on one line, the button moves under the address (`ViewThatFits`), and the address uses middle truncation.

### 10. Import glyph centred in its round button

- `square.and.arrow.down` sits 1.2 pt below the centre of its round button (`GlassScaffold.swift:276`): its tray makes
  the ink bottom-heavy. Requirement: its ink is vertically centred within 0.5 pt, by drawing it to its outline at the
  shared symbol height (`resizable().scaledToFit()` as the other symbols in the bar) or by an offset computed from the
  symbol's own size, never a fixed number of points.

## Not in scope (owner decision or system behaviour)

- Bottom bar gaps to ink: 44.0 / 43.7 / 37.7 / 38.3 pt. Rule 15 fixes the palette symbol (28.7 pt of ink framed as
  wide as the 40.3 pt dpi emblem) and rule 7 keeps the scan symbol on the axis; equal gaps would move it 5.7 pt off.
  Only a colour glyph as wide as the emblem would satisfy both, which is a rule change.
- Sheet content against the sheet's grabber (233 pt) and the main axis: the system's 76 pt right safe area on sheets
  versus 84 pt in the window. Settings' inline title at the leading edge. Both are the system's.
- Card focus: the second round "..." menu inside the pane (rule 18 mandates it on the iPhone) and the thumbnail strip
  (24 pt leading, 6 pt trailing) that overflows and scrolls by design.
- Photos done grid 1.0 pt below the pane's centre (at the threshold).

## Done when

`swiftlint --fix` is clean and `Tools/verify.sh` is green, and on the iPhone simulator: a tap on either wheel changes
the value, the selected symbol and number are legible under the lens, no sheet button truncates, and items 3, 7, 8 and
10 measure within 1 pt.
