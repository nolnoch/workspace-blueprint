---
type: directive
id: D-0008
title: "Decide what the principles decide"
description: "state the choice and principle; only product or business calls go to the human, with a recommendation"
status: stable
scope: claude-md
trigger: ["which would you prefer"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["decisions"]
---
# Decide what the principles decide

## Rule

Decide what the principles decide: state the choice and its principle, with no options menu. Check checkable facts. Only product or business calls go to the human, with a recommendation.

## Why

Options menus push decisions the rules already make back onto the human.

## Apply when

Facing a choice with more than one plausible path.
