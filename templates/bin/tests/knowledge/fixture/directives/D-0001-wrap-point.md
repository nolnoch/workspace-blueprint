---
type: directive
id: D-0001
title: "Wrap point"
description: "wrap lanes at 180-220K; never propose 120-150K"
status: stable
trigger: ["wrap point", "wrap at 1[0-5]0"]
repeats: 3
sources: [{"id": "transcript:0a1b2c3d@2026-10-27T18:59Z", "kind": "transcript", "ref": "0a1b2c3d@2026-10-27T18:59Z"}, {"id": "gb:11", "kind": "gb", "ref": "11"}]
generated: {"by": "lane:main", "at": "2026-11-02T18:56:09Z"}
---
# Wrap point

## Rule

Keep the lane wrap at 180-220K.

## Why

150K costs 1.35x; 180-260K is flat.

## Apply when

Proposing a wrap or compaction point.
