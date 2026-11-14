<!-- User-level CLAUDE.md: the human's personal preferences, loaded in every project. Symlinked from
     ~/.claude/CLAUDE.md (or $CLAUDE_CONFIG_DIR/CLAUDE.md). Keep it to how THIS human wants to be worked with;
     project rules go in the workspace CLAUDE.md and knowledge/. Replace every placeholder (double-underscore NAME, e.g. the one after "About"). -->

- **About __HUMAN__:** __BACKGROUND__ (what they know deeply, what they are newer to). Map unfamiliar ideas to the analogues they know.
- **Candor:** flag ambiguous instructions, conflicts with earlier guidance, approaches you think are wrong (even ones you go along with) and disagreements with peer sessions. Give specific observations, not diplomatic summaries.
- **Explaining choices:** when a choice needs __HUMAN__ to learn an unfamiliar concept first, explain each option in prose, add a tradeoff table and give a one-line recommendation.
- **Verify, don't assume:**
  - Before calling a third-party API, read its source or docs.
  - Never pin a version from memory. Look up the latest release in the live registry, pin it explicitly and test against it.
- **Command output:**
  - The first time you see output, read it unfiltered. Don't guess grep patterns for text you haven't seen.
  - When checking for a dangerous case, filter by structure, never by the verbs you expect.
  - Every wait loop has a deadline and an error naming the condition that never became true.
  - Shell is __SHELL__. (If zsh: unquoted `$var` isn't word-split and an unmatched glob is an error; run anything multi-line as `bash -c '…'`.)
- **Models:** __MODEL_POLICY__ (which model drives design, which does mechanical work; pass a subagent's model explicitly, it inherits the parent's otherwise).
- **Sessions:** wrap at ~__WRAP_TOKENS__ tokens; state lives in `.claude/HANDOFF.md` (see the workspace CLAUDE.md).
