---
type: directive
id: D-0007
title: "It works needs a run"
description: "claiming something works needs a run; a never-run path is deleted or ticketed"
status: stable
scope: claude-md
trigger: ["should work now"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["verification"]
---
# It works needs a run

## Rule

'It works' needs a run (a test, replay, logs or E2E); reading code isn't enough. A path that never ran is deleted or ticketed.

## Why

Unrun paths claimed as working hid failures until they mattered.

## Apply when

Reporting that something works or is done.
