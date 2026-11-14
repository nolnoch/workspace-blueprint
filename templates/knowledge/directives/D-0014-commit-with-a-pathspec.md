---
type: directive
id: D-0014
title: "Commit with a pathspec"
description: "commit with a pathspec after git diff --cached; never --no-verify"
status: stable
scope: claude-md
trigger: ["git commit -a"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["git"]
---
# Commit with a pathspec

## Rule

Commit with a pathspec after checking git diff --cached. Amend only unpushed commits. Never --no-verify.

## Why

Unscoped commits swept in other lanes' work.

## Apply when

Committing.
