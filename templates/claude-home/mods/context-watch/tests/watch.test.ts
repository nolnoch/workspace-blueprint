import { expect, test } from 'claude-code/testing'
import type { On } from 'claude-code'

const measure = (tokens: number) => ({
  context: { tokens, window: 1_000_000, percent: Math.round(tokens / 10_000) },
  rateLimits: [],
  changed: ['context' as const],
})

const read = { tool: 'Read', file_path: '/tmp/x' }
const MIN = 60_000

// Stands in for the engine: a lane dir whose .claude/ holds HANDOFF.md at `file.mtimeMs`
// (or no handoff when `file` is null); `clock.now` is the wall clock. `live.tokens` is
// the fill $.session.usage() reports: a measurement sets it, as a response does, and a
// test can move it with no measurement, as the responses inside one turn do.
function engine(
  on: On,
  file: { mtimeMs: number } | null,
  clock = { now: 1000 + MIN },
  live: { tokens?: number } = { tokens: 0 },
  others: Record<string, number> = {},
) {
  on('session.measure', (_, e) => {
    live.tokens = e.context.tokens
    return { changed: e.changed }
  })
  on('tool.call', () => ({ result: 'ok' }))
  on('session.cwd', () => ({ value: '/lane' }))
  on('session.root', () => ({ value: '/lane' }))
  on('clock.now', () => ({ value: clock.now }))
  on('session.usage', () => ({
    value: { startedAt: 0, context: { tokens: live.tokens, window: 1_000_000 }, rateLimits: [], cost: {} },
  }) as never)
  on('fs.list', () => ({
    value: Object.entries({ ...(file === null ? {} : { 'HANDOFF.md': file.mtimeMs }), 'HANDOFF-archive.md': 9_999_999, ...others }).map(
      ([name, mtimeMs]) => ({ name, kind: 'file' as const, size: 10, mtimeMs, isLink: false }),
    ),
  }))
}

const notes = (r: { context?: readonly string[] }) => (r.context ?? []).join('\n')

// Runs `n` main-loop tool calls and returns how many carried a reminder.
async function count($: { tool: { call: (e: never) => Promise<{ context?: readonly string[] }> } }, n: number) {
  let hits = 0
  for (let i = 0; i < n; i++) {
    if (notes(await $.tool.call(read as never)) !== '') hits++
  }
  return hits
}

test('no reminder below 180K', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(150_000))
  expect(notes(await $.tool.call(read as never))).toBe('')
})

test('between 180K and 200K a stale handoff gets a rewrite nudge, not a wrap', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never) // first sighting: the handoff counts as current at 20K
  await $.session.measure(measure(190_000))
  const note = notes(await $.tool.call(read as never))
  expect(note).toMatch(/Context ~190K; \/lane\/\.claude\/HANDOFF\.md was last written ~170K tokens ago/)
  expect(note).not.toMatch(/fresh_start/)
  expect(await count($, 7)).toBe(0)
  expect(notes(await $.tool.call(read as never))).toMatch(/context-watch/)
})

test('a stray HANDOFF-x.md does not shadow HANDOFF.md in the nudge', async ($, on) => {
  engine(on, { mtimeMs: 1000 }, undefined, undefined, { 'HANDOFF-current-new.md': 1 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(190_000))
  expect(notes(await $.tool.call(read as never))).toMatch(/\/lane\/\.claude\/HANDOFF\.md was last written/)
})

test('a fresh stray HANDOFF-x.md does not stand in for a stale HANDOFF.md', async ($, on) => {
  const others = { 'HANDOFF-current-new.md': 500 }
  engine(on, { mtimeMs: 100 }, undefined, undefined, others)
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(190_000))
  others['HANDOFF-current-new.md'] = 2000
  expect(notes(await $.tool.call(read as never))).toMatch(/\/lane\/\.claude\/HANDOFF\.md was last written ~170K/)
})

test('no HANDOFF.md: the nudge reads the newer when it sorts first by name', async ($, on) => {
  engine(on, null, undefined, undefined, { 'HANDOFF-a.md': 500, 'HANDOFF-b.md': 100 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(190_000))
  expect(notes(await $.tool.call(read as never))).toContain('/lane/.claude/HANDOFF-a.md was last written')
})

test('no HANDOFF.md: the nudge reads the newer when it sorts last by name', async ($, on) => {
  engine(on, null, undefined, undefined, { 'HANDOFF-a.md': 100, 'HANDOFF-b.md': 500 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(190_000))
  expect(notes(await $.tool.call(read as never))).toContain('/lane/.claude/HANDOFF-b.md was last written')
})

test('no HANDOFF.md: a write to the older named file counts as a write', async ($, on) => {
  const others = { 'HANDOFF-a.md': 1000, 'HANDOFF-b.md': 500 }
  engine(on, null, undefined, undefined, others)
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(190_000))
  others['HANDOFF-b.md'] = 2000
  expect(notes(await $.tool.call(read as never))).toBe('')
})

test('between 180K and 200K a current handoff gets nothing', async ($, on) => {
  const file = { mtimeMs: 1000 }
  engine(on, file)
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(185_000))
  file.mtimeMs = 2000
  expect(await count($, 10)).toBe(0)
})

test('past 200K it wraps even when the handoff was just written', async ($, on) => {
  const file = { mtimeMs: 1000 }
  engine(on, file)
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(205_000))
  file.mtimeMs = 2000 // the model just rewrote HANDOFF.md
  const note = notes(await $.tool.call(read as never))
  expect(note).toMatch(/Context ~205K, past the ~200K wrap target/)
  expect(note).toMatch(/At the next safe point/)
  expect(note).toMatch(/check its CURRENT section still holds \(written ~0K tokens ago\)/)
  expect(note).toMatch(/fresh_start/)
  expect(await count($, 7)).toBe(0)
  expect(notes(await $.tool.call(read as never))).toMatch(/fresh_start/)
})

test('the wrap asks for a rewrite when the handoff is stale by tokens', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(210_000))
  expect(notes(await $.tool.call(read as never))).toMatch(
    /rewrite its CURRENT section in place, naming any step left in flight \(last written ~190K tokens \/ 1 min ago\)/,
  )
})

test('the wrap asks for a rewrite when the handoff is near the fresh_start age limit', async ($, on) => {
  const clock = { now: 1000 + MIN }
  engine(on, { mtimeMs: 1000 }, clock)
  await $.session.measure(measure(200_000))
  expect(notes(await $.tool.call(read as never))).toMatch(/check its CURRENT section still holds/) // first sighting
  clock.now = 1000 + 16 * MIN
  await $.session.measure(measure(204_000))
  expect(await count($, 7)).toBe(0)
  expect(notes(await $.tool.call(read as never))).toMatch(
    /rewrite its CURRENT section in place, naming any step left in flight \(last written ~4K tokens \/ 16 min ago\)/,
  )
})

test('past 230K it reminds every other call and says to wrap before optional steps', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(232_000))
  expect(notes(await $.tool.call(read as never))).toMatch(
    /Context ~232K, past the ~200K wrap target; auto-compact fires at ~267K\. Wrap now, before test runs, commits.*don't wait on a running subagent: .*fresh_start/,
  )
  expect(await count($, 6)).toBe(3)
})

test('the wrap with no handoff says to create one', async ($, on) => {
  engine(on, null)
  await $.session.measure(measure(205_000))
  expect(notes(await $.tool.call(read as never))).toMatch(/create \.claude\/HANDOFF\.md with a CURRENT section/)
})

test('a /clear inside a turn is seen on the next call, with no measurement', async ($, on) => {
  const live = { tokens: 0 as number | undefined }
  engine(on, { mtimeMs: 1000 }, undefined, live)
  await $.session.measure(measure(251_000))
  expect(notes(await $.tool.call(read as never))).toMatch(/Context ~251K/)
  live.tokens = undefined // the new window before its first response
  expect(await count($, 3)).toBe(0)
  live.tokens = 52_000
  expect(await count($, 3)).toBe(0)
  live.tokens = 205_000 // grown inside the same turn
  expect(notes(await $.tool.call(read as never))).toMatch(/Context ~205K, past the ~200K wrap target/)
})

test('the count is live inside a turn, not the last measurement', async ($, on) => {
  const live = { tokens: 0 as number | undefined }
  engine(on, { mtimeMs: 1000 }, undefined, live)
  await $.session.measure(measure(150_000))
  expect(notes(await $.tool.call(read as never))).toBe('')
  live.tokens = 235_000
  expect(notes(await $.tool.call(read as never))).toMatch(/Context ~235K.*Wrap now/)
})

test('no reminder on a subagent call', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(250_000))
  expect(notes(await $.tool.call({ ...read, agentId: 'sub-1' } as never))).toBe('')
})

test('a compaction resets staleness', async ($, on) => {
  engine(on, { mtimeMs: 1000 })
  await $.session.measure(measure(20_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(299_000))
  await $.tool.call(read as never)
  await $.session.measure(measure(40_000))
  await $.tool.call(read as never) // the hook sees the drop on the first call after it
  await $.session.measure(measure(185_000))
  expect(notes(await $.tool.call(read as never))).toMatch(/Context ~185K.*last written ~185K/)
})
