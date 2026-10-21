---
name: delegate-spec
description: Write a spec for a self-contained change and hand it to Codex in a fresh worktree with Tools/delegate.sh, then review and verify the result. Use when the user asks to delegate, hand off or parallelize an implementation task in this repo.
---

# Delegate a spec

1. Pick a task that touches its own files. If it overlaps files you are editing, do it here instead.
2. Write `docs/specs/<topic>-spec.md`: a title, then a short problem paragraph naming the files and types involved, then bullet requirements. Include the catalog strings for all 8 languages when UI text changes, and the Swift Testing tests (file and cases) that prove it. Match the existing specs in `docs/specs/`.
3. Start the run in the background, since it takes minutes:
   `Tools/delegate.sh <branch> "Implement docs/specs/<topic>-spec.md"`
   It creates a worktree from `main`, runs Codex without committing, and prints the worktree path. The summary lands in `/private/tmp/claude-501/codex-<branch>.txt`.
4. Read the summary, then the diff in the worktree. Do not trust the summary alone.
5. Run `Tools/verify.sh <worktree path>` (see the verify skill). Fix or send back anything that fails.
6. Present the diff and the verify line to the user. Merge or commit only when asked; never push unless asked.
