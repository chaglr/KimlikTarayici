---
name: ui-snapshot
description: Rebuild and relaunch the Mac app and the iPhone app, take screenshots and check alignment against the window axis. Use after any visual change to the glass interface, before saying it looks right.
---

# UI snapshot

1. Run `Tools/snapshot.sh <scratchpad>/shots` (add `mac` or `ios` to do one). It rebuilds, waits for the old Mac process to exit (otherwise `open` revives the old build), relaunches, and saves `mac-860x620.png`, `mac-420x620.png`, `iphone-light.png`, `iphone-dark.png`. It takes a few minutes; run it in the background.
2. Look at every shot with Read. Check against `docs/specs/glass-interface-spec.md`: controls on the window's vertical axis, equal widths in groups, no clipped text, no white text where the spec asks for soft grey, nothing overlapping the window buttons or Share.
3. For numbers, take one `app_screenshot` of the Mac window with the computer-use tools and read the accessibility frames: the centre x of the bottom group and of the pane must equal half the window width (430 at 860 pt), within 1 pt. Report the numbers, not "looks centred".
4. The iPhone shots cannot show taps, gestures or popovers. Use XcodeBuildMCP (in `.mcp.json`) to tap and swipe in the simulator, or say plainly that they were not tried.
5. Report which shots you looked at, what you measured and anything that broke a spec rule.
