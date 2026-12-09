# Type switch wheel, remaining symmetry fixes, dpi reset on launch

The working tree on `main` holds a large uncommitted change set from the owner's design round (glass interface,
symmetry, dpi chooser). Build on it: never revert, reformat or "clean up" changes you did not make, and do not commit.
Shared UI lives in `Sources/KimlikTarayici/Views/Glass/`; platform differences use `#if os(iOS)` / `#if os(macOS)`.
The owner wants everything meticulously symmetric and Apple-native, on Mac and iPhone alike.

## 1. The type switch becomes a wheel like the dpi chooser

`GlassTypeSwitch` (`GlassTypeSwitch.swift`) shows ID Cards / Photos / Documents as three buttons with a sliding blue
frame. The owner wants the same wheel as `GlassResolutionChooser` in the same file (the dpi chooser):

- Extract the wheel into one generic view (for example `GlassWheel<Value: Hashable, Item: View>`) and use it for both,
  so both behave and look exactly alike. Keep it in `GlassTypeSwitch.swift` (no new Swift files: a new file must also be
  added to the git-ignored `KimlikTarayici.xcodeproj/project.pbxproj` for the iOS check in `Tools/verify.sh`).
- Mechanics, as the dpi chooser has them now: horizontal `ScrollView` + `.scrollTargetLayout()` +
  `.scrollTargetBehavior(.viewAligned)`, `.contentMargins` of half the free width so the first and last item can reach
  the middle, `.scrollPosition(id:anchor: .center)`; a tap on an item scrolls it to the middle with
  `ScrollViewReader.scrollTo(_:anchor: .center)` (setting the bound position alone did not move it); the choice is taken
  in `onScrollPhaseChange` when the phase becomes `.idle`, but only after the wheel was moved by a finger or a tap (it
  reports `.idle` as soon as it appears).
- Look: a lens fixed in the middle, over the items, `.glassEffect(.clear, in: .capsule)`, `.allowsHitTesting(false)`, no
  accent tint; the centred item `.primary`, the others `.secondary`; each item scales up to 1.2 as it nears the lens
  (`visualEffect` on its distance from the scroll view's centre); both ends fade with the same horizontal gradient mask;
  `.sensoryFeedback(.selection, …)` on iPhone; no accent colours anywhere in either wheel.
- The type switch stays open all the time (it is the toolbar control; it does not close like the dpi chooser). The
  selected type reads straight from `AppState.scanMode` (Single and Batch both count as ID Cards) and a choice sets it
  through the existing `select(_:)`; never keep a separate copy in `@State` (the toolbar rebuilt the view and a copy
  started at ID Cards).
- Items are the mode symbols drawn to a fixed height (`Image(systemName:).resizable().scaledToFit()`, no side bearings).
  iPhone: every tap target at least 44 pt, and the switch keeps its own glass capsule (`glassEffect(.regular, in:
  .capsule)`) because the iPhone toolbar does not draw one; the Mac toolbar draws it.
- Accessibility: `accessibilityRepresentation` as a segmented `Picker` of the three titles (plain buttons in the toolbar
  lost their names on redraw); Reduce Motion turns the scaling animation off; Cmd-1/2/3 keep working
  (`AppCommands.swift`).
- Update rule 4 in `docs/specs/glass-interface-spec.md` to describe the wheel instead of the frame.

## 2. Remaining symmetry findings

An audit measured these asymmetries over 1 pt from screenshots (Mac at 2x, iPhone Duo simulator at 3x). Another agent
started fixing them and was stopped part way; its edits are in `GlassScannerPanel`, `GlassIDFlow`, `GlassMetrics`,
`GlassCardFocus`, `GlassIntelligencePanel`, `GlassPanels`, `GlassOutputSheet`. Check each item in the code, keep what is
already fixed, and fix the rest structurally (equal `Spacer`s, equal sizes in pairs, one shared constant) rather than with
offsets that only hold for one font size:

- Bottom bar: the three round buttons (scanner status, From File, Apple Intelligence) must have one diameter.
- Card focus: the round edit and exit buttons at the top right must all have one diameter and equal gaps; More and Close
  the same size.
- Type switch capsule centred on the window axis (it sat 2 pt right on the Mac).
- ID flip and done grids: centred vertically in the pane; a card's "Card N" caption at the same height whether or not
  Apple Intelligence adds its type chip; front image and back placeholder of a pair the same width, the same gap in
  every pair.
- Scanner and Apple Intelligence columns: header rows aligned with the form rows below, the two columns mirrored.
- Output sheet: preview and form with the same outer margins; the layout tiles' content vertically centred.
- Documents done: the "Add Pages" menu button's title centred in the button.
- First-run guide sheet: equal top and bottom insets.
- Settings: the Templates tab uses the same content margins as the other tabs.

## 3. The ID Cards resolution resets on launch (Mac)

At launch the app showed 1200 dpi in the ID Cards capsule while the stored value was 300, and afterwards `defaults read
local.kimliktarayici.app dpi` gave 1200 without the user touching the resolution. Find what rewrites it (look at
`OutputSettings.use(_:)`, `OutputSettings.adopt(resolutions:)`, `ScannerConnection` and `AppState.scanMode.didSet`),
fix the cause so a stored per-mode resolution survives a launch and a scanner's resolution list arriving, and add a
Swift Testing test in `Tests/KimlikTarayiciTests/` that fails before the fix.

## Done when

- `swiftlint --fix` was run and `Tools/verify.sh` prints lint 0, build 0, all tests passing, strings OK, ios 0 errors.
- No new user-visible strings (if one is unavoidable, add it with `python3 Tools/add-string.py` in all 8 languages).
- Swift Testing (`@Test`, `#expect`) only; strict concurrency (`@MainActor` UI, `Sendable` models).
- Nothing committed; finish with a summary listing every file changed and what was left undone.
