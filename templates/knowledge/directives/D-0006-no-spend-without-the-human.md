---
type: directive
id: D-0006
title: "No spend without the human"
description: "nothing that costs money starts until the human has a measured per-run and total estimate"
status: stable
scope: claude-md
trigger: ["kick off the (eval|sweep) now"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["spend"]
---
# No spend without the human

## Rule

Nothing that costs money (API evals, cloud resources, LLM-driven tests) starts until the human has a per-run and total estimate priced from a measured run. A found automatic spend path is turned off on dev first, then reported.

## Why

Uncapped eval runs spent a prepaid balance many times over in two days.

## Apply when

Starting anything billed: API calls in bulk, cloud resources, paid CI.
