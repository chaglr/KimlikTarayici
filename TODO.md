# TODO (continue from here in a fresh session)

State (2026-10-10): main is green. `Tools/verify.sh` = lint 0, build 0, 234 tests pass (0 failed), strings OK.
The app was NOT rebuilt after the last merges; rebuild with build.command only when the user will test.

## Done (do not redo)
- Section 8 UI items: mode picker, mode-switch overlap, Documents styling and duplicate controls, A4 empty placeholder, drag and drop, Delete with undo, Share, first-run guide.
- Apple Intelligence activity pill and popover (Vision/MRZ/Foundation Models steps), thumbnail glow.
- Onboarding labels fixed ("Previous"/"Finish"; "Apple Intelligence" branding).
- PDF import capped at 50 pages with a warning.
- Searchable PDF (invisible OCR layer) for Documents and ID A4 export, default on.
- Accessibility: template delete confirmation, spoken card status, warning dismiss label.
- Review findings fixed: shared ID files removed after sharing; rotate after undo resolves page by id; undo restarts recognition; removed cards clear their activity trace (all removal paths).

## Test coverage
- App test target `KimlikTarayiciTests` exists (Tests/KimlikTarayiciTests). It links and runs under `swift test`.
- Covered: `DocumentsController.restoreDeleted` insert position and selection.
- NOT covered: the `canEdit` guard branch of `restoreDeleted` (`scanningSide` and `isEditing`/`isExporting` are private(set); forcing them needs a production change).
- NOT covered: the other review fixes (rotate by id after undo, undo restarts recognition, card removal clears its trace, share-folder cleanup, deck restore). Next candidates: CardDeck and IntelligenceActivity, which build from injectable inits; the share cleanup touches the file system and NSSharingService.

## Open items
1. Device tests (needs the user and the printer):
   - Share to Mail, Messages and AirDrop; confirm the attachment still arrives after the share folder is removed.
   - Preview: search and select text in a saved searchable PDF.
   - Drop a PDF with more than 50 pages; confirm the warning.
   - Undo during OCR restarts recognition.
   - Intelligence pill and scanner chip at narrow widths.
   - Local Network permission under the name Beam Scan (from the old TODO section 2).
2. ~~`restoreDeleted` (DocumentsController) has no canEdit guard~~ DONE (2026-10-10, committed 243b07e).
3. Decision for the user: searchable-PDF default for ID PDFs (on = ID numbers become extractable text). Ask before changing.
4. Older device checks from sections 2-7 of the earlier handoff: printer scans, print size 85.6 mm, Apple Intelligence on real cards (German ID, passport, driving licence).

## Tools
- Tools/delegate.sh <branch> "<task>": Codex in a worktree under /private/tmp/claude-501.
- Tools/verify.sh [worktree]: one-line check. Verify on the host, not inside a sandbox.
- Tools/merge-strings.py <Localizable.xcstrings>: resolves catalog conflicts (keeps ours, adds theirs-only keys).
- Specs for finished work live in Tools/*-spec.md.
