---
type: directive
id: D-0001
title: "Workspace rules apply everywhere"
description: "workspace rules apply to every repo; a repo's CLAUDE.md holds only its own rules and wins inside it"
status: stable
scope: claude-md
trigger: ["workspace rule doesn't apply here"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["rules"]
---
# Workspace rules apply everywhere

## Rule

Workspace rules apply to every repo under the workspace root. A repo's CLAUDE.md holds only repo-specific rules; on a conflict the repo rule wins inside that repo and the human is told so one side gets fixed.

## Why

One rule set, with local exceptions visible instead of silently diverging.

## Apply when

Writing or reading a repo CLAUDE.md rule that touches workspace method.
