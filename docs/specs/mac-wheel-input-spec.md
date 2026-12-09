# Mac wheel input: trackpad, mouse drag and arrow keys that slide

Follows `docs/specs/type-switch-wheel-spec.md`. `GlassWheel` in `Sources/KimlikTarayici/Views/Glass/GlassTypeSwitch.swift`
is the dial used by the dpi chooser (`GlassResolutionChooser`) and the toolbar type switch (`GlassTypeSwitch`). It is
built on a horizontal `ScrollView` with `.scrollTargetBehavior(.viewAligned)`, which works with a finger on iPhone. On
the Mac it does not: a `#if os(macOS)` overlay (`Color.clear` with a `DragGesture`) was added so a mouse drag and a
click step the wheel, but that overlay also swallows the trackpad's two-finger swipe, and the arrow keys and clicks call
`ScrollViewProxy.scrollTo` inside `withAnimation`, which jumps on the Mac instead of sliding. The working tree on
`main` holds a large uncommitted change set: build on it, never revert or reformat changes you did not make, do not
commit.

## Requirements (macOS only; iPhone behaviour must stay exactly as it is)

- On macOS, draw the wheel without a `ScrollView`: an `HStack` of the item cells moved by an offset, so its position is
  fully under our control. The centred index is the state; the offset is `-index * cell` plus the live drag/scroll
  delta, with margins so the first and last value can reach the lens in the middle (as now).
- A mouse drag (`DragGesture(minimumDistance: 0)`) moves the wheel live with the pointer; on release it snaps to the
  nearest value with `.smooth(duration: 0.3)`. A press without movement (under 4 pt) on a side value slides that value
  to the middle.
- Trackpad two-finger horizontal swipe and the mouse wheel move the wheel live and snap at the end. Use scroll-wheel
  events while the pointer is over the wheel (for example `onContinuousHover` plus an `NSEvent` local monitor for
  `.scrollWheel`, removed when the pointer leaves or the view disappears): use `scrollingDeltaX`, falling back to
  `scrollingDeltaY` when there is no horizontal delta; snap when the gesture and its momentum phase end (or after a
  short pause for wheels without phases). Consume the events only while over the wheel.
- Left and right arrow keys (already focus-driven for the dpi wheel, `takesKeys`) and clicks step one value with the
  same 0.3 s smooth slide, never a jump. Reduce Motion: no slide, no zoom.
- Keep everything else of the wheel: the clear glass lens fixed in the middle with the centred item drawn crisp on it,
  the zoom of items near the lens (up to 1.2; compute it from the offset), the edge fade mask, the callbacks `picked`
  (a value settled; the dpi chooser closes 3 s after the last one), `moving` (any movement; cancels that close),
  `confirmed` (centred value clicked again, Return, Escape, focus lost: close at once), and the selection semantics
  (a value applies only after the user moved the wheel).
- The type switch in the toolbar uses the same Mac wheel, so it gets the same trackpad, drag and click behaviour.
- Put the pure step arithmetic (drag or scroll delta to a target index, clamped to the values) in a small `Sendable`
  helper and test it with Swift Testing in `Tests/KimlikTarayiciTests/` (a drag of 1.4 cells steps 1, of -2.6 cells
  steps -3, clamped at both ends, a press under 4 pt on the slot right of the centre steps +1).
- No new Swift files (a new file must also be added to the git-ignored `KimlikTarayici.xcodeproj/project.pbxproj` for
  the iOS check); keep files under 400 lines for swiftlint (move helpers into an existing Glass file if needed).
- No new user-visible strings.

## Done when

`swiftlint --fix` was run and `Tools/verify.sh` prints lint 0, build 0, all tests passing, strings OK, ios 0 errors
(your sandbox may fail Vision or export tests that pass outside it: say so). Nothing committed. Finish with a summary of
at most 12 lines listing the files changed.
