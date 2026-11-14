---
type: directive
id: D-0002
title: "Rules live only in knowledge/"
description: "rules, rulings and durable facts live only in knowledge/, written through bin/knowledge with a source"
status: stable
scope: claude-md
trigger: ["add (it|this) to (memory|the handoff) as a rule"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
verified: [{"by": "human:__HUMAN_HANDLE__", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["knowledge"]
---
# Rules live only in knowledge/

## Rule

Rules, rulings and durable facts live only in knowledge/, one record per file, written only through bin/knowledge, each with a source id. Handoffs and memory never restate rules.

## Why

Rules spread across a large CLAUDE.md, harness memory and handoffs had no provenance and could not be retired; sources stop paraphrase hardening into fake rules.

## Apply when

Recording a rule, ruling or durable fact.
