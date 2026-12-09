# Plan: guided calibration with fixed corners and a picture

Owner request (2026-11-09): the calibration should always start at the **top right** of the glass, as the user sees
it, and each step should **show** where the card goes. Code: `CalibrationSheet` (view), `CalibrationController`
(steps), `Calibration.card(in:corner:)` (measurement, unchanged).

## Why fixed corners work
The card lies face down and the scanner reads it from below, so the scan image is the glass mirrored left-right.
The measurement needs the card in the image's top-left, then bottom-right; for the user looking down at the glass
that is the **top right**, then the **bottom left**. Seen on the owner's HP OfficeJet 5200: a card at the top right
passed the first corner step.

Limit: "top" assumes the scan starts at the back of the glass (the hinge side), as on the HP. On a scanner that
starts at the front, top and bottom swap. The measurement already rejects a card in the wrong quarter, so the user
gets a message, not a wrong calibration. The message should then name the corner (see step 4).

## Steps
1. **Names and texts by the user's view.** Titles: "Empty Glass" → "Top-Right Corner" → "Bottom-Left Corner".
   Texts: step 2 "Press an ID card lengthwise into the top-right corner of the glass, against both edges, and close
   the lid."; step 3 "Move the card diagonally into the bottom-left corner, against both edges, and close the lid."
   Replaces "Starting Corner" / "Opposite Corner" and the vague "where the scan starts". Strings in 8 languages,
   old keys removed.
2. **A fixed picture per step** above the text: the glass as seen from above (A4 portrait, 216 × 297), "Back
   (hinge)" along the top edge and "Front" along the bottom so the user can orient it, and the card (85.6 × 54,
   lengthwise) in its corner:
   - Empty Glass: the glass alone.
   - Top-Right: the card at the top right, in the accent colour.
   - Bottom-Left: the card at the bottom left in the accent colour, its previous place at the top right in the
     quiet fill, and an arrow symbol (`arrow.down.left`) between them.
   Drawn with system colours (`.tint`, `.quaternary`, `.secondary` stroke), the paper's small corner on the glass,
   the card's own ID-1 corner. Accessibility: one label per picture ("ID card in the top-right corner of the glass").
   Reduce Motion: no animation (the picture changes with the step, a fade at most).
3. **Sheet size.** 440 × 300 pt fits text only; with the picture about 440 × 460 on the Mac. The summary keeps its
   own size. iPhone: the picture scales to the sheet's width.
4. **Wrong corner message.** When the card is not found in the step's quarter, say which corner was expected ("No
   card found in the top-right corner. …"), in place of the general message, so a front-start scanner is easy to
   spot.
5. **Spec.** Rule 1 forbids hand-drawn shapes; add the calibration picture as the second exception (beside
   `SideRectEditor`), at the owner's request, with its colours and contents fixed as in step 2.

## Not chosen
**The empty-glass scan as the picture:** it shows white glass and the lid, nothing that says where the card goes; it
also exists only after the first scan and looks different on every scanner. A fixed picture is instant, the same
every time, and can show the card and the arrow.

## Done means
Each step's title, text and picture name the same corner; a 4× crop of each picture; VoiceOver label read; the
owner runs a real calibration on the HP; `Tools/verify.sh` green; an entry in `UI_AUDIT.md`.
