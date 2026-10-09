# UI input B (views/state only)
1. Drag and drop: dropping image files (png/jpg/heic/tiff) or PDFs onto the main window imports them as if scanned (ID mode: run the existing card detection pipeline; Photos: add as photos; Documents: append pages). Show a drop highlight. Reject other types quietly.
2. Delete key: with a card/photo/page selected in its list/rail, Delete (and Backspace) removes it, with Undo (cmd-Z) via UndoManager if feasible; add an Edit menu item.
3. Share menu: a ShareLink / NSSharingServicePicker toolbar button and File > Share that shares the current output (PDF or images) via a temp file; disabled when nothing to share.
Keep @MainActor for UI, Sendable models, Swift 6 strict concurrency. New strings into Localizable.xcstrings for all 8 languages (Turkish source). Add Swift Testing tests for any pure logic (e.g. type filtering). Run Tools/verify.sh at the end.
