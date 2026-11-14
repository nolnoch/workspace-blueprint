---
type: directive
id: D-0009
title: "Wrap at about the wrap point"
description: "wrap a session at the configured wrap point (~200K tokens); never propose 120-150K"
status: stable
scope: claude-md
trigger: ["wrap at 1[0-5]0k"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["sessions"]
---
# Wrap at about the wrap point

## Rule

Wrap the session (rewrite the handoff, then clear) at about the configured wrap point, ~200K tokens. Auto-compaction is only a backstop.

## Why

Measured: wrapping at 150K cost 1.35x per unit of work vs 200K; a fresh session spends its first 60-120K re-reading.

## Apply when

Proposing or choosing a point to wrap, clear or compact a session.
