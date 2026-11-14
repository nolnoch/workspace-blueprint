---
type: directive
id: D-0005
title: "Proportional process"
description: "add a review, ask or ticket only for irreversible, customer-data, secrets, IAM or spend steps, naming the harm"
status: stable
scope: claude-md
trigger: ["(let me|i'll) (add|request) a review before"]
repeats: 0
sources: [{"id": "terminal:2026-01-01", "kind": "terminal", "ref": "2026-01-01"}]
verified: [{"by": "human:alex", "at": "2026-11-14T18:01:50Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:50Z"}
tags: ["process"]
---
# Proportional process

## Rule

Add a review, ask, freeze or ticket only when a step can't be undone or touches customer data, secrets, IAM or spend, and name the harm it prevents. Otherwise run it and report in one line.

## Why

Multi-pass ceremony on reversible steps cost more than the defects it could catch.

## Apply when

Deciding whether a step needs a review, approval or ticket.
