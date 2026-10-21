# TODO (continue from here in a fresh session)

State (2026-10-21): branch main, last commit see `git log`. Earlier UI work described below is committed.
Last full check: `Tools/verify.sh` = lint 0, build 0, 270 tests pass (0 failed), strings OK.
Git remote: origin = private GitHub repo chaglr/KimlikTarayici (SSH). Push only when asked.

## Done this session (committed)
- Card cut at the real ID-1 size (85.6 x 53.98 mm), transparent rounded corners (3.18 mm), alpha kept through redraws.
- PDF pages rasterized at true scale; card detection at 150 dpi; front/back pairing; overlap dedupe.
- One Kimlik mode: several cards on the glass switch to batch. Batch saves as one PDF by default
  ("How to Save?" still offers separate pages). Shortcuts: Cmd-1 ID Cards, Cmd-2 Photos, Cmd-3 Documents.
- From File is one action (top bar, File menu Cmd-I, drag and drop). Per-side import buttons removed.
- Fixed header: both column toggles sit at fixed positions; column headers carry no toggles.
- Top bar: four groups on one control height; system dividers between columns; sliding mode selector.
- Output panel: size options inline; the Advanced row toggles on its whole width.
- Imported files keep the default name and do not open the type question (camera scans still ask).

## Uncommitted (in the working tree; built and relaunched, not yet checked after the last edits)
- Output actions: save (primary) and print (secondary) in one glass group; "Scan a card first" help text.
- Card tile: height follows the card proportion; the card is centred with an equal 12 pt inset.
- Matte text: opaque text tokens (textPrimary, textSecondary, textTertiary, onPrimaryGlass) and an opaque root text colour.
- Mode direction is set in AppState.scanMode didSet, before the view rebuilds; ContentView uses state.modeMovesForward.
- Compact "+" (new card) button in the left top-bar group; device chip moved to the right group.
- Top-bar icons: 15 pt medium everywhere.

## Open items
1. The mode selector is not horizontally centred: the left and right groups have different widths.
2. Visual check: slide direction (Kimlik -> Photos moves content left), toggle sizes, text tone.
3. Column dividers: confirm they stop at the header edge and do not run under the toolbar.
4. Batch save end to end (needs several cards on the glass); the separate-pages option still works.
5. Device tests with the printer: share to Mail, Messages, AirDrop; searchable PDF text selection in Preview;
   50-page warning; undo during OCR; narrow-width top bar; Local Network permission (relaunch after granting it).
6. Older device checks: printer scans, 85.6 mm print size, Apple Intelligence on real cards.

## Decisions taken
- ID PDFs never get the searchable OCR layer; OCR on IDs only names files.
- The device picker stays in the output panel (manual IP entry depends on it).
- "Apple Intelligence model is still downloading" is the system state (modelNotReady), not an app bug.

## Tools
- `Tools/verify.sh`: lint, build, tests and strings in one line.
- `./build.command`: release build into "Beam Scan.app"; rebuild before testing in the app.
- Project docs must be English (the strings check rejects Turkish characters in .md).
  The Turkish UI proposal lives outside the repo: ~/Documents/BeamScan-Docs/UI-UPGRADE-PROPOSAL.md.
