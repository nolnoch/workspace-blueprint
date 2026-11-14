---
type: directive
id: D-0015
title: "Reach the human through the PM"
description: "lanes reach the human through the PM with question, ruled-out, recommendation, unblocks"
status: stable
scope: claude-md
trigger: ["waiting for the human to answer"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["bus"]
---
# Reach the human through the PM

## Rule

Lanes reach the human through the PM: send the question, what you ruled out, your recommendation and what the answer unblocks, then keep working. Direct-to-human only for a prod go, a security incident, a restart only they can do, or a PM silence over 30 minutes.

## Why

Watching every lane directly was unsustainable context switching for the human.

## Apply when

Needing a decision from the human.
