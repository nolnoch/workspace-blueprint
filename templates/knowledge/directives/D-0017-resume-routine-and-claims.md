---
type: directive
id: D-0017
title: "Resume routine and claims"
description: "after /clear run dm_inbox; claim shareable work and respect others' claims"
status: stable
scope: claude-md
trigger: ["skip(ping)? (the )?dm_inbox"]
repeats: 0
sources: [{"id": "terminal:2026-01-01", "kind": "terminal", "ref": "2026-01-01"}]
verified: [{"by": "human:alex", "at": "2026-11-14T18:01:51Z"}]
generated: {"by": "lane:example", "at": "2026-11-14T18:01:51Z"}
tags: ["bus"]
---
# Resume routine and claims

## Rule

After a /clear run dm_inbox (pushes don't survive it). At each resume list agents, set your status, claim shareable work before starting it, and respect others' claims.

## Why

Unread DMs were lost across clears; two lanes duplicated unclaimed work.

## Apply when

Resuming after /clear, compaction or restart; picking up shareable work.
