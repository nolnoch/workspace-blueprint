---
type: directive
id: D-0011
title: "Keep going; never end on intent"
description: "keep going after each item; never end a turn on a statement of intent"
status: stable
scope: claude-md
trigger: ["i'll (now|next) (start|do|run)"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["sessions"]
---
# Keep going; never end on intent

## Rule

Keep going after each item; stop only for a blocker needing the human or at the wrap. Never end a turn on a statement of intent: make the next work's first tool call or name the blocker.

## Why

Announce-then-stop turns stall unattended lanes for hours.

## Apply when

Ending a turn.
