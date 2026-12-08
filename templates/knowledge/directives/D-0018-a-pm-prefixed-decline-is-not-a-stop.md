---
type: directive
id: D-0018
title: "A PM-prefixed decline is not a stop"
description: "a dialog decline whose feedback starts with the PM's prefix is the PM's: apply it and carry on"
status: stable
scope: claude-md
trigger: ["wait(ing)? for the (human|user) to (respond|reply|answer)"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
generated: {"by": "lane:example", "at": "2026-12-08T15:46:31Z"}
tags: ["bus", "approvals"]
---
# A PM-prefixed decline is not a stop

## Rule

A declined permission dialog whose feedback starts "PM (<PM handle>), not <human>, declined this:" came from the PM through bin/pm-answer, not from the human. Apply the correction it names and carry on with your queued work; if the correction is unclear, ask the PM on the bus. A bare decline, or "Interrupted · What should Claude do instead?" with no feedback, may be the human or a PM answer that failed safe: DM the PM before you stop and wait.

## Why

A lane that took a PM decline for the human's own No parked for two hours waiting for the human to speak; a bare decline reads to the lane as "stop and wait for the user".

## Apply when

A tool call you made was declined or interrupted at its permission dialog.
