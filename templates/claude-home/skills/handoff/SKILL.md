---
name: handoff
description: >-
  Rewrite the lane's .claude/HANDOFF.md CURRENT section in place so a fresh session, or this one
  after auto-compaction, resumes cleanly. Use at every checkpoint (ticket filed or closed, run
  landed, commit made), before any long edit, on a context-watch reminder, and at the wrap.
---

# Handoff

Rewrite the lane's handoff so a fresh session, or this one after auto-compaction, resumes cleanly. Main context authors this itself: it summarizes what *this* session did, which a clean agent would otherwise have to reverse-engineer from the transcript.

**When:** at every checkpoint (ticket filed or closed, run landed, commit made), before any long edit, and whenever a `[context-watch]` reminder appears on a tool result. The soft wrap is ~200K tokens; auto-compaction near 267K is only the backstop, and after a `/clear` or a compaction the SessionStart hook (`hooks/inject-handoff.sh`) re-injects **only the CURRENT section**. A stale CURRENT section is all the resumed session knows.

**Hard rule: no arch-doc work here.** Mid-ticket code is an intermediate state; documenting it is churn and transiently wrong. Arch docs reconcile only at ticket close.

## Which file

The lane's own `HANDOFF*.md` in the session's `.claude/`: `.claude/HANDOFF.md` at the root of the lane's worktree, or the state file the repo's CLAUDE.md names. Never edit another lane's handoff. If none exists, create `.claude/HANDOFF.md` with a `# HANDOFF — <lane> lane (<scope>)` title. History goes to `HANDOFF-archive.md` beside it. Keep both out of git: check that the repo's `.gitignore` covers them, and add `.claude/HANDOFF*.md` if it doesn't.

## File layout

```
# HANDOFF — <lane> lane (<scope>)
**Mandate:** / **Context budget:** / **Handoff rules:**   (stable preamble; keep it short)
## START HERE (<date> ~<HH:MM>Z): <one-line state>
...CURRENT body...
<!-- END CURRENT -->
...nothing else, or reference notes that never need re-injection...
```

- **CURRENT** = everything above the `END CURRENT` marker line, preamble included. Keep it **≤ ~6K chars**: the hook prints only that part (hook stdout is capped at 10K; without the marker it truncates at 8K).
- **Rewrite CURRENT in place.** Do not stack addenda, checkpoint headers or `▶▶▶` markers on top of older ones. Replace the whole section with the state as of *now*; a superseded line (a sha, a gate, an order such as "don't fetch until X") is deleted or rewritten, never layered over.
- **Never overwrite the whole file blindly.** Edit the CURRENT section and keep the marker. Leave `HANDOFF-archive.md` alone except to prepend to it.
- **Find the marker only at line start.** A scripted rewrite must locate it as a whole line (`^<!-- END CURRENT -->`), as the hook does, never as a bare substring: prose that quotes the marker matches first, and the splice then duplicates the preamble and older sections. Don't quote the literal marker in handoff prose; call it the `END CURRENT` marker. After a rewrite, `grep -c '^<!-- END CURRENT -->'` must print 1 and the `# HANDOFF` title must appear once.
- **Archive, don't delete.** When rewriting drops something still worth archaeology (a finished phase, a superseded plan), first prepend it to `HANDOFF-archive.md` (newest first) under a dated `##` heading. Routine state that was simply superseded can just go.

## What CURRENT holds

Dense and declarative. The reader is the next instance of you, not a human. No preamble prose, no decision recaps beyond what prevents relitigation.

- **State:** the spec, phase or unit, and where you are in it; the last landed commit and the deployed version; uncommitted working-tree state.
- **Next:** the immediate next action, concretely, then the queued items in order.
- **Open threads:** unresolved items, with the options if known; who owns cross-lane items.
- **Decisions made:** only those the next session would otherwise reopen.
- **Facts that matter:** non-obvious things learned this session that the next step depends on, and the commands or scripts in play.
- **Working set:** the files and line ranges the next step needs (`path:start–end`), each with the conclusion already reached about it, so the next session reads those ranges or skips them instead of re-reading whole files.
- **Gotchas:** traps hit this session that would recur.

Tickets filed or closed this session go in by key, with no narrative.

## After writing

Check the CURRENT length (`sed '/^<!-- END CURRENT -->/q' <file> | wc -c` ≤ ~6000). In a long-form lane, go straight on to the next queued item; ending the turn isn't a handoff step. At a deliberate wrap, answer the bus, then call `fresh_start` and end the turn.
