import type { Register } from 'claude-code'

import type { Watch } from '../types'
import { findHandoff } from './handoff'

// Two reminders, riding on tool results (model-visible, user-invisible):
//
// - Wrap, by size alone: past the ~200K wrap target it tells the main loop to wrap and
//   fresh_start, however current the handoff is. Gating this on staleness meant a lane
//   that checkpoints diligently was never told to wrap and ran into auto-compact
//   (15 of 29 compactions, 2026-10-15..19).
//
// Auto-compact fires near 267K, not at CLAUDE_CODE_AUTO_COMPACT_WINDOW (300K): the engine
// holds back an output reserve (30 of 38 auto-compactions 2026-10-15..19 fired at
// 256–274K). The urgent band starts at 230K so a lane has ~35K tokens, about ten tool
// calls, to wrap; at 250K+ the old band left 1–20K and none of 10 such lanes made it.
// - Staleness, below the wrap target: from 180K, a handoff unwritten for 30K+ tokens gets
//   a nudge to rewrite CURRENT so the wrap itself is quick.
//
// Staleness is tokens added since the handoff's mtime last changed.

const ref = { plugin: 'context-watch', key: 'watch' } as const
// sinceNag starts high so the first crossing reminds at once.
const fresh: Watch = { tokens: 0, writtenAt: 0, mtimeMs: null, sinceNag: 1_000_000 }

// fresh_start refuses a handoff older than 20 minutes; ask for a rewrite a little before.
const MAX_AGE_MS = 15 * 60_000
// Tokens since the last write past which the wrap text asks for a rewrite, not a check.
const WRAP_STALE = 10_000
const COMPACT_AT = '~267K'

type Handoff = { path: string; staleTokens: number; ageMs: number } | null

// Highest band first. `every`: main-loop tool calls between reminders.
const WRAP = [
  {
    from: 230_000,
    every: 2,
    lead:
      'Wrap now, before test runs, commits or other steps that can wait for the resume (finish first only a step ' +
      "that can't be cut mid-way: a push, a rebase, a prod action), and don't wait on a running subagent:",
  },
  { from: 200_000, every: 8, lead: 'At the next safe point (not mid-push, mid-rebase or mid-run),' },
]
const STALE = { from: 180_000, stale: 30_000, every: 8 }

function handoffStep(h: Handoff): string {
  if (h === null) {
    return 'create .claude/HANDOFF.md with a CURRENT section above <!-- END CURRENT -->'
  }
  const k = Math.round(h.staleTokens / 1000)
  const min = Math.round(h.ageMs / 60_000)
  if (h.staleTokens >= WRAP_STALE || h.ageMs >= MAX_AGE_MS) {
    return `if this session owns ${h.path}, rewrite its CURRENT section in place, naming any step left in flight (last written ~${k}K tokens / ${min} min ago)`
  }
  return `if this session owns ${h.path}, check its CURRENT section still holds (written ~${k}K tokens ago)`
}

function wrapNote(tokens: number, lead: string, h: Handoff): string {
  return (
    `[context-watch] Context ~${Math.round(tokens / 1000)}K, past the ~200K wrap target; auto-compact fires at ${COMPACT_AT}. ` +
    `${lead} ${handoffStep(h)}, reply to pending bus messages, then call fresh_start and end the turn.`
  )
}

function staleNote(tokens: number, h: Handoff): string {
  const where =
    h === null
      ? 'no HANDOFF*.md found under .claude/, so create one'
      : `${h.path} was last written ~${Math.round(h.staleTokens / 1000)}K tokens ago`
  return (
    `[context-watch] Context ~${Math.round(tokens / 1000)}K; ${where}. At the next checkpoint, if this session owns ` +
    `that handoff, rewrite its CURRENT section in place (≤ ~6K chars above <!-- END CURRENT -->) so the ~200K wrap is quick.`
  )
}

export const register: Register = on => {
  on('tool.call', async ($, e, next) => {
    const ran = await next(e)
    if (e.agentId !== undefined || ran.deny !== undefined) {
      return ran
    }

    // Read the fill live on every call: session.measure fires only at the end of a
    // main-thread turn, so a count cached from it lags a whole autonomous turn, and
    // after /clear it kept reporting the old window (~251K on a fresh 52K session).
    const tokens = (await $.session.usage()).context.tokens
    if (tokens === undefined) {
      return ran // a new window no response has reported on yet
    }
    const { value: prev = fresh } = await $.state.get(ref)
    // A compaction or /clear drops the window; the re-injected handoff is current again.
    const value = tokens < prev.tokens / 2 ? { ...fresh, mtimeMs: prev.mtimeMs } : prev
    const found = await findHandoff($)
    let watch = { ...value, tokens, sinceNag: value.sinceNag + 1 }
    let handoff: Handoff = null
    if (found !== null) {
      const { path, mtimeMs } = found
      // First sighting (startup, resume) counts the handoff as current now; after
      // that, an mtime change is a write.
      if (watch.mtimeMs === null || mtimeMs !== watch.mtimeMs) {
        watch = { ...watch, writtenAt: watch.tokens }
      }
      watch = { ...watch, mtimeMs }
      handoff = { path, staleTokens: watch.tokens - watch.writtenAt, ageMs: (await $.clock.now()) - mtimeMs }
    }

    const stale = watch.tokens - watch.writtenAt
    const wrap = WRAP.find(b => watch.tokens >= b.from)
    let note: string | null = null
    if (wrap !== undefined) {
      if (watch.sinceNag >= wrap.every) {
        note = wrapNote(watch.tokens, wrap.lead, handoff)
      }
    } else if (watch.tokens >= STALE.from && stale >= STALE.stale && watch.sinceNag >= STALE.every) {
      note = staleNote(watch.tokens, handoff)
    }
    if (note !== null) {
      watch = { ...watch, sinceNag: 0 }
    }
    await $.state.set(ref, watch)

    return note === null ? ran : { ...ran, context: [...(ran.context ?? []), note] }
  }).catch(($, e, next) => next(e))
}
