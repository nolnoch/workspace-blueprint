---
type: concept
id: C-context-window
title: "Context window"
description: "how much text a session holds, and why sessions wrap before it fills"
status: stable
generated: {"by": "lane:example", "at": "2026-11-14T18:00:05Z"}
---
# Context window

A session's context window holds the system prompt, loaded files and the conversation so far. Cost per turn grows with it, and very long contexts degrade recall, so sessions wrap well before the limit; see the wrap directive in [directives](../directives/index.md).
