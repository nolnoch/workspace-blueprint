---
type: decision
id: R-2026-01-01-01
title: "Weekly backlog sweep"
description: "the PM lane sweeps the backlog every Monday and reports in the evening digest"
status: stable
decided_at: "2026-01-01"
scope: pm
sources: [{"id": "terminal:2026-01-01", "kind": "terminal", "ref": "2026-01-01"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:00:05Z"}
---
# Weekly backlog sweep

## Ruling

"Sweep the backlog weekly, Mondays, and tell me only what needs me."

## Context

Tickets were going stale without anyone noticing.

## Effect

The PM lane runs the sweep each Monday; other lanes leave backlog grooming to it.
