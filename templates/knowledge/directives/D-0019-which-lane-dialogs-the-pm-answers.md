---
type: directive
id: D-0019
title: "Which lane dialogs the PM answers"
description: "answer routine reversible lane dialogs via bin/pm-answer; prod, spend, secrets, IAM, deletions, permissions go to the human"
status: stable
scope: pm
trigger: ["send-keys.*(enter|c-m).*(dialog|proceed)"]
repeats: 0
sources: [{"id": "terminal:__SETUP_DATE__", "kind": "terminal", "ref": "__SETUP_DATE__"}]
generated: {"by": "lane:example", "at": "2026-12-08T15:46:31Z"}
tags: ["approvals", "lanes"]
---
# Which lane dialogs the PM answers

## Rule

Answer a lane permission dialog only through bin/pm-answer, run bare by its absolute path, after reading the whole dialog (if its top is cut off, zoom the pane with `tmux resize-pane -Z -t <pane>`, capture, unzoom). Answer Yes yourself only to a command that is reversible and stays inside the workspace and its dev resources: reads, builds, tests, local git, pushes and dev deploys the repo CLAUDE.md allows. Answer No, with the reason and the corrected form, to a command a rule already settles against. Never answer a dialog that touches prod, spends money, reads or writes secrets or credentials, changes IAM or other permissions, deletes data, users or history, or widens what agents may do (settings, allow rules, hooks, mode switches): send it to the human with the dialog text, your recommendation and what it unblocks, and tell the lane it waits on the human. A dialog in your own pane (DIALOG-PM) is the human's alone. When unsure, it goes to the human.

## Why

Lanes sat for hours on dialogs nobody watched, and dialogs are friction, not review (invariant 10), so the PM clears routine ones; every step that can't be undone stays with the human.

## Apply when

bin/dialogwatch prints DIALOG, or a lane asks you to answer its dialog.
