---
type: directive
id: D-0003
title: "The human's words are only what they typed"
description: "quote the human only verbatim with a message id; anything else is labelled a summary"
status: stable
scope: claude-md
trigger: ["the human said we must"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["attribution"]
---
# The human's words are only what they typed

## Rule

The human's words are only what they typed (terminal, or a bus message marked human). Quote them verbatim with the message id, or label the text a session's summary.

## Why

A summary hardened into a rule the human never set and was quoted as theirs.

## Apply when

Citing, quoting or attributing anything to the human.
