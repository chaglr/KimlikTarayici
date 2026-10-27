#!/bin/zsh
# Claude Code PostToolUse hook for Edit/Write. Reads the tool call as JSON on stdin.
# Fixes lint, then warns (exit 2, so Claude sees it) about what would fail later: Turkish text in Swift, and AppKit
# names outside a macOS guard in the shared UI library that the iPhone app also compiles.
f=$(jq -r '.tool_input.file_path')
cd "$CLAUDE_PROJECT_DIR" || exit 0
case "$f" in
  *.xcstrings) swift Tools/check-strings.swift; exit 0 ;;
  *.swift) ;;
  *) exit 0 ;;
esac
swiftlint --fix --quiet "$f" >/dev/null 2>&1
warnings=()
# The Turkish letters are escapes so that this file passes the same check.
# Only the letters no other app language has (g with breve, dotless i, s with cedilla, dotted capital I): German
# and French test data use the shared ones (c with cedilla, o and u with umlaut) legitimately.
turkish=$(perl -CSD -ne 'print "$.:$_" if /[\x{11f}\x{131}\x{15f}\x{11e}\x{130}\x{15e}]/' "$f" | head -3)
[[ -n $turkish ]] && warnings+=("Turkish text in $f (all code, comments and tests are English):"$'\n'"$turkish")
if [[ $f == */Sources/KimlikTarayici/* ]] && ! grep -qE '#if (os\(macOS\)|canImport\(AppKit\))' "$f"; then
  appkit=$(grep -nE '\b(import AppKit|NS(Color|Image|View|Workspace|Application|App|PrintInfo|SharingService)\b|onExitCommand|SettingsLink)' "$f" | head -3)
  [[ -n $appkit ]] && warnings+=("AppKit outside a macOS guard in $f breaks the iPhone build; wrap it in #if os(macOS):"$'\n'"$appkit")
fi
(( ${#warnings} )) || exit 0
print -l -- $warnings >&2
exit 2
