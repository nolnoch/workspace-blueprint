---
type: directive
id: D-0012
title: "Lanes live outside the repos"
description: "lanes run in <ws>/.lanes/<repo>/<lane> via bin/lane up; main checkouts are read-only anchors"
status: stable
scope: claude-md
trigger: ["claude --worktree"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["lanes"]
---
# Lanes live outside the repos

## Rule

Lanes run in <workspace>/.lanes/<repo>/<lane>, made by bin/lane up. Each repo's main checkout is a read-only anchor; only the PM runs at the workspace root.

## Why

Worktrees nested inside repos multiplied, filled disks and loaded the anchor repo's rules into every lane.

## Apply when

Starting work in a repo, or making a worktree.
