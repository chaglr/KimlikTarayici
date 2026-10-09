#!/bin/zsh
# Starts Codex on a spec in a fresh worktree. Usage: Tools/delegate.sh <branch> "<instruction>"
# Prints only the worktree path; the result summary lands in /private/tmp/claude-501/codex-<branch>.txt.
set -e
repo="$(cd "$(dirname "$0")/.." && pwd)"
branch="$1"; shift
wt="/private/tmp/claude-501/wt-${branch//\//-}"
git -C "$repo" worktree add -q -b "$branch" "$wt" main
codex exec -s workspace-write -C "$wt" -o "/private/tmp/claude-501/codex-${branch//\//-}.txt" \
  "$* Follow the repo rules in HANDOFF.md. Do not commit. End with a summary of at most 8 lines." \
  < /dev/null > "/private/tmp/claude-501/codex-${branch//\//-}.log" 2>&1
echo "$wt"
