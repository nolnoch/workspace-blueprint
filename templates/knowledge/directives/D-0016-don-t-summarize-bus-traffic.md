---
type: directive
id: D-0016
title: "Don't summarize bus traffic"
description: "the bus is for coordination and PM routing; only the PM reports to the human"
status: stable
scope: claude-md
trigger: ["here's a summary of the bus"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:51Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:51Z"}
tags: ["bus"]
---
# Don't summarize bus traffic

## Rule

The bus is for technical coordination and PM routing. Don't relay the human's decisions unasked and don't summarize bus traffic for the human; only the PM reports, and only what needs them.

## Why

Reflexive relays and summaries cost the human attention and plan tokens.

## Apply when

Writing to the human about other sessions' messages.
