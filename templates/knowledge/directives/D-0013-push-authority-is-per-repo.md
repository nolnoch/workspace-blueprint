---
type: directive
id: D-0013
title: "Push authority is per repo"
description: "each repo's CLAUDE.md sets its push authority and deploy branches; never carry them across repos"
status: stable
scope: claude-md
trigger: ["main is dev everywhere"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["git"]
---
# Push authority is per repo

## Rule

Each repo's CLAUDE.md states its push authority and which branches deploy where. Never carry one repo's branch rule to another.

## Why

The same branch name deploys to prod in one repo and to dev in another.

## Apply when

Pushing or merging.
