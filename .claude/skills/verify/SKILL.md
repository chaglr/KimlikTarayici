---
name: verify
description: Run the one-line repo check (lint, build, tests, strings) and report the result. Use before telling the user a change is done, and after delegated work.
---

# Verify

1. Run `Tools/verify.sh` (pass a worktree path to check one, default is this repo). It takes several minutes; run it in the background.
2. Read the single output line: `lint: N issues | build: N issues | ✔ N tests failed: N | strings: ...`.
3. Anything non-zero is a failure. Run the failing part alone for detail: `swiftlint`, `swift build 2>&1 | xcbeautify`, `swift test`, or `swift Tools/check-strings.swift`.
4. Report the line verbatim, plus what you fixed. Say plainly if a check was skipped or failed.
