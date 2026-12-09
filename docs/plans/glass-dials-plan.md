# Plan: the scan capsule and the type switch

Scope: the bottom capsule (Colour, Scan, Resolution and its dpi wheel) and the toolbar type switch (ID Cards,
Photos, Documents). Polish inside `docs/specs/glass-interface-spec.md` (rules 1, 4, 9, 15, 16); no new layout.
Code: `GlassStepSplitButton`, `GlassColorToggle` (`GlassScaffold.swift`), `GlassTypeSwitch`,
`GlassResolutionChooser`, `GlassDPIEmblem` (`GlassTypeSwitch.swift`), `GlassMacWheel`, `GlassWheelStep`
(`GlassWindowBehavior.swift`).

## What was tried (Mac, dark, demo scanner, 2026-11-08)
Frame bursts at ~10 fps with `screencapture -l`, accessibility frames from the window.

| # | Action | Result |
|---|--------|--------|
| 1 | Colour toggle | Works. Symbol swaps with no transition. The button's frame goes 33 → 36 pt and Scan moves 404 → 405: the capsule re-lays out. Palette is drawn monochrome; the code comment says "in its own colours". |
| 2 | Open dpi wheel | Works; capsule keeps its width. One frame shows the symbols as **blurred blobs** before the wheel appears (rule 1: nothing blurs). Ends show **fragments** of the next values ("0" of 100, "6" of 600). |
| 3 | Leave it open | Closes by itself after 3 s, cleanly (no blur), the dpi frame grows back. |
| 4 | Click a neighbour (300) | Works, value applied. A click during the ~0.3 s opening was lost. After the pick the wheel stays open another 3 s. |
| 5 | Scroll over the dpi wheel | **Not tried**: it reads scroll only while hovered, and a background scroll carries no hover. |
| 6 | Type switch, accessibility press on the visible Photos symbol (x 471) | **Selected Documents.** The accessibility segments sit at 400 / 434 / 467, the drawn symbols at 430 / 470 / 510. |
| 7 | Type switch via the menu (Cmd-2) or accessibility | Jumps to the new kind with **no slide**; the lens **flashes** bright for a frame. A drag or click on the wheel itself slides (code). |
| 8 | Type switch at rest on ID Cards / Documents | One empty slot at the end, the third kind off-lens (open item P3). |
| — | Pointer drag and click on the type wheel, arrow keys, Reduce Motion, iPhone | **Not tried live** (background input goes through accessibility; iPhone simulator shots are blank, P6). Read from code: the type wheel takes no keyboard focus; Reduce Motion turns off scaling and slides. |

Kept as decided by the owner (not in this plan): equal gaps to the ink over Scan sitting exactly on the axis
(`GlassColorToggle` comment); the wheel as the type control (rule 4); one tinted thing per step (rules 9, 13).

## Plan, in order

### 1. Type switch: accessibility matches the picture (done 2026-11-09, a Slider representation; verified live)
- Problem: #6. VoiceOver, Full Keyboard Access and Voice Control act on segments that are not where the symbols
  are, and can pick the wrong kind.
- Change: drop the hidden segmented `Picker` representation. Make the wheel one accessibility element, label "Type",
  value the kind's title, `.accessibilityAdjustableAction` for increment and decrement, and one named action per kind
  (`.accessibilityAction(named:)`), so every kind is reachable even when off-lens.
- Check: Accessibility Inspector frames; VoiceOver swipe up/down changes the kind; Voice Control "Photos".

### 2. dpi wheel opens without a blur (done 2026-11-09: fades, no interactive glass; one faint frame remains, accepted)
- Problem: #2, rule 1.
- Change: give both branches of `GlassStepSplitButton` an explicit `.transition(.opacity)`, and stop the capsule's
  `.interactive()` press glow from blooming over the switch (glow only while pressed, or none on this capsule).
- Check: 10 fps burst of the opening; no frame without sharp symbols or numbers.

### 3. Colour toggle does not move the capsule (done 2026-11-09, owner chose the fixed box; verified)
- Problem: #1, the palette is 3 pt wider than the half circle.
- Change: draw both symbols in one fixed box (the wider symbol's width), so the toggle keeps its frame and Scan
  never shifts. Equal gaps stay as the owner chose them.
- Check: accessibility frames before/after a toggle are identical.

### 4. dpi wheel ends show whole values or none (done 2026-11-09, verified)
- Problem: #2, half-cut "0" and "6".
- Change: fade the track to clear at the capsule's inner edge, or draw only the neighbours that fit whole
  (`GlassMacWheel` mask stops), so the end shows whole numbers or nothing.
- Check: zoomed crops at 200, 300 (middle) and at the first and last value.

### 5. One motion for every way the type changes (done 2026-11-09, verified; the "flash" is the active-window glass)
- Problem: #7. Menu, keyboard shortcut, import and accessibility jump; the wheel slides; the lens flashes.
- Change: in `GlassMacWheel.reset()`, when the selection changes from outside and the wheel is not being touched,
  slide to the new slot with the same `.smooth(duration: 0.3)` (none under Reduce Motion). Find the flash: the clear
  glass lens re-renders on the jump; animating the offset should remove it, otherwise keep the lens identity stable.
- Check: bursts of Cmd-1/2/3 show the slide and no bright frame.

### 6. The dpi wheel closes sooner after a deliberate pick (done 2026-11-09, measured ~0.6 s)
- Problem: #4, 3 s feels slow once a value was clicked.
- Change: after a click or Return, close after ~0.6 s (enough to see the value land); keep 3 s only for "opened and
  left alone" and for scroll/drag, where more steps may follow.
- Check: burst after a click; test of the close timing logic if it moves into a small type.

### 7. Taps during the opening are not lost (closed 2026-11-09: fixed by step 2, verified, no code)
- Problem: #4.
- Change: accept the gesture from the first frame of the wheel (no hit-testing gap while it fades in).
- Check: open and click within 0.2 s.

### 8. Colour toggle gets the system's symbol transition (done 2026-11-09, seen in a burst)
- Change: `.contentTransition(.symbolEffect(.replace))` on the symbol (system motion; off under Reduce Motion).
- Check: burst of a toggle.

### 9. Keyboard for the type switch (withdrawn 2026-11-09: the toolbar focus ring came back; Cmd-1/2/3 stay)
- Change: let the type wheel take focus with Full Keyboard Access and step with the arrow keys, as the dpi wheel
  does; Cmd-1/2/3 stay.
- Check: Tab to the switch, Left/Right change the kind.

## Sizes and positions (Mac, measured on 2× captures)

| Control | Size | Set by |
|---------|------|--------|
| Type switch (toolbar) | 120 × 36 pt | `GlassTypeSwitch.cell` 40 × 3, height 36 |
| Share (toolbar) | 36 pt circle | system toolbar |
| Scan capsule | 192 × 36 pt | `GlassMetrics.controlHeight`, `capsuleSegment` 64 × 3 |
| Scanner, From File, Apple Intelligence | 28 pt circles | `.controlSize(.large)` |
| Step buttons | 176 × 28 pt | `.controlSize(.large)`, `GlassStepButton.width` |
| dpi number | 9.5 pt bold rounded | `GlassMetrics.dpiEmblemFontSize` |

**Sizes.** The bottom row mixes two heights: the capsule is 36 pt, the round buttons and the step buttons beside it
28 pt. `GlassMetrics` promises one control height (36) "so everything lines up", and the toolbar above uses 36 for
both of its controls. In Photos and Documents the 36 pt capsule and a 28 pt Save button stand side by side.

### 10. One height in the bottom row: 36 pt (done 2026-11-09, owner approved)
- Change: round buttons and step buttons to 36 pt on the Mac (`.controlSize(.extraLarge)` or a 36 pt frame), the
  same as the capsule and the toolbar. Widths stay (176 pt step buttons, `bottomRowMinimum` 560 holds). The pane
  loses 8 pt of height at the bottom.
- Why bigger rather than the capsule smaller: the capsule's symbols (17 pt, scan 24 pt) need the 36 pt height; at
  28 pt they would touch its edge. 36 pt also matches the toolbar, so top and bottom rows read as one system.
- Check: accessibility frames, every control in the row 36 pt tall, centres on one line; 420 pt window still wraps
  to two rows cleanly.

### 11. dpi number readable (done 2026-11-09, 11 pt; 1200 not seen)
- Change: 9.5 pt is under the ~11 pt that macOS uses for its smallest control text. Raise to 11 pt and let the
  emblem grow to fit (it already sizes to its ink); check that the capsule's equal gaps still hold at 1200 dpi.
- Check: zoomed crop of the emblem at 150, 600 and 1200 dpi.

**Positions, logically.** Measured on the window axis (all within 1 pt).
- Toolbar: the type switch in the middle (what kind of work), Share at the right (what to do with the result). The
  system's place for both. Right.
- Bottom left, scanner and From File: both answer "where does the input come from", a pair. Right.
- Bottom middle, the capsule: colour and resolution are the settings of the scan in its middle, so the main action
  sits between the two choices that shape it. Right; the Scan symbol is the one tinted thing and 7 pt larger.
- Bottom right, Apple Intelligence: it reads what was scanned, the last step, and mirrors the scanner across the
  axis. Right.
- Step buttons right of the capsule (Photos, Documents) or alone on the axis (ID Cards): the order follows the work,
  set the scan, then deliver. Right.
- No move proposed. The one weak spot is size, not place: at 28 pt the round buttons read lighter than the capsule
  between them, which step 10 fixes.

## Decisions for the owner
- **A. Ends of the type switch (P3):** keep the wheel's empty end slot (now), or let the lens move to the end item
  while the track stays put at the ends, so all three kinds are always visible. Changes how rule 4 reads.
- **B. Palette colours:** keep the palette monochrome and fix the code comment (one tinted thing per step), or draw
  it in its own colours as the comment says.

## Not in this plan
iPhone (needs P6 first), the Scan symbol's position (owner's choice), new controls or layouts.

## Done means
Each step: before/after burst or crop in `screenshots/`, accessibility frames where the step is about frames,
`Tools/verify.sh` green, an entry in `UI_AUDIT.md`. No commit until the owner has tried it.
