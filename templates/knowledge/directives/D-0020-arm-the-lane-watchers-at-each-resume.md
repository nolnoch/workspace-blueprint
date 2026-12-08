---
type: directive
id: D-0020
title: "Arm the lane watchers at each resume"
description: "pgrep first, then arm missing dialogwatch/idlewatch Monitors; re-arm each on expiry; act on DIALOG, IDLE, GONE"
status: stable
scope: pm
trigger: ["(re-?arm|start).*(dialogwatch|idlewatch).*again"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
generated: {"by": "lane:example", "at": "2026-12-08T15:46:31Z"}
tags: ["lanes"]
---
# Arm the lane watchers at each resume

## Rule

At each resume, run `pgrep -af "bin/(dialogwatch|idlewatch)"` and arm only the missing watchers, each under its own Monitor: `<workspace>/bin/dialogwatch` and `<workspace>/bin/idlewatch --grayboard <grayboard binary>`. The Monitor tool caps a watch (30 minutes when this was written): re-arm each one on its expiry notice. On DIALOG, read the dialog and answer or route it (the dialog directive). On IDLE, read the pane, then DM the lane its next work or route its question to the human; never type into a lane's input box. On GONE, read the lane's handoff and relaunch it with `bin/lane up` if work remains. After a Claude Code upgrade, run `bin/idlewatch --once` and check each state against its pane: the watchers read the screen, and its wording changes between releases.

## Why

A PM that didn't re-arm lost its dialog and idle watch silently, one armed twice reported every event twice, and a footer reworded in a Claude Code release hid a lane's dialog from a watcher that still ran.

## Apply when

Resuming the PM after /clear, compaction or restart; a watcher's Monitor expired; a Claude Code upgrade.
