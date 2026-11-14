---
type: directive
id: D-0010
title: "Handoff CURRENT discipline"
description: "state lives in .claude/HANDOFF.md CURRENT, <= ~6K chars, rewritten in place, with a Working set"
status: stable
scope: claude-md
trigger: ["append (an|a new) (addendum|update) to the handoff"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["sessions"]
---
# Handoff CURRENT discipline

## Rule

Session state lives in .claude/HANDOFF.md: CURRENT sits above the END CURRENT marker, stays at or under ~6K chars, is rewritten in place with only what is true now, and keeps a Working set of path ranges with conclusions.

## Why

Layered handoff addenda misled resumed sessions into acting on superseded lines.

## Apply when

Any checkpoint: ticket filed or closed, commit, run landed, before a long edit, at the wrap.
