import { expect, mock, test } from 'claude-code/testing'
import type { On } from 'claude-code'

const TOOL = 'mcp__fresh-start__fresh_start'
const NOW = 10_000_000

type Log = { commands: string[]; prompts: string[]; toasts: string[] }

// Stands in for the engine: a lane dir whose .claude/ holds HANDOFF.md at `mtimeMs`
// (null: no handoff), and records the slash commands and prompts the mod submits.
function engine(on: On, handoff: { mtimeMs: number } | null, opts: { failMcp?: boolean; mcpDown?: boolean; files?: Record<string, number>; rootFiles?: Record<string, number> } = {}): Log {
  const log: Log = { commands: [], prompts: [], toasts: [] }
  const entries = (files: Record<string, number>) =>
    Object.entries(files).map(([name, mtimeMs]) => ({ name, kind: 'file' as const, size: 10, mtimeMs, isLink: false }))
  on('session.cwd', () => ({ value: '/lane' }))
  on('session.root', () => ({ value: opts.rootFiles ? '/root' : '/lane' }))
  on('fs.list', (_, e) => ({
    value: e.path.startsWith('/root/')
      ? entries(opts.rootFiles ?? {})
      : entries({ ...(handoff === null ? {} : { 'HANDOFF.md': handoff.mtimeMs, 'HANDOFF-archive.md': NOW }), ...opts.files }),
  }))
  on('tool.register', () => ({ value: { tool: TOOL } }))
  on('command.run', (_, e) => {
    if (opts.failMcp && e.command === 'mcp') throw new Error('unknown server')
    log.commands.push(e.args ? `${e.command} ${e.args}` : e.command)
    return { text: '' }
  })
  on('prompt.submit', (_, e) => {
    log.prompts.push(e.text)
    return { text: e.text }
  })
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  on('mcp.call', (_, e) => {
    if (opts.mcpDown) throw new Error(`MCP server ${e.server} is not connected`)
    return { value: { content: [], isError: false } }
  })
  on('ui.toast', (_, e) => {
    log.toasts.push(e.text)
    return { value: undefined }
  })
  return log
}

const call = (resume?: string) => ({ tool: TOOL, ...(resume === undefined ? {} : { resume }) }) as never

test('refused without a handoff; nothing queued', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, null)
  const ran = await $.tool.call(call('go'))
  expect(ran.deny).toMatch(/no HANDOFF/)
  await clock.advance(5_000)
  expect(log.commands).toEqual([])
  expect(log.prompts).toEqual([])
})

test('refused when the handoff is stale; the refusal names the file it checked', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW - 45 * 60_000 })
  const ran = await $.tool.call(call('go'))
  expect(ran.deny).toMatch(/\/lane\/\.claude\/HANDOFF\.md was last written 45 min ago/)
})

const FRESH = NOW - 60_000
const STALE = NOW - 45 * 60_000

test('no HANDOFF.md: the fresh named file passes when it sorts first by name', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { files: { 'HANDOFF-a.md': FRESH, 'HANDOFF-b.md': STALE } })
  expect((await $.tool.call(call('go'))).deny).toBeUndefined()
})

test('no HANDOFF.md: the fresh named file passes when it sorts last by name', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { files: { 'HANDOFF-a.md': STALE, 'HANDOFF-b.md': FRESH } })
  expect((await $.tool.call(call('go'))).deny).toBeUndefined()
})

test('no HANDOFF.md, both stale: the refusal names the newer when it sorts last', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { files: { 'HANDOFF-a.md': NOW - 90 * 60_000, 'HANDOFF-b.md': STALE } })
  expect((await $.tool.call(call('go'))).deny).toMatch(/HANDOFF-b\.md was last written 45 min ago/)
})

test('no HANDOFF.md, both stale: the refusal names the newer when it sorts first', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { files: { 'HANDOFF-a.md': STALE, 'HANDOFF-b.md': NOW - 90 * 60_000 } })
  expect((await $.tool.call(call('go'))).deny).toMatch(/HANDOFF-a\.md was last written 45 min ago/)
})

test('a stale stray HANDOFF-x.md does not shadow a fresh HANDOFF.md', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: FRESH }, { files: { 'HANDOFF-current-new.md': STALE } })
  expect((await $.tool.call(call('go'))).deny).toBeUndefined()
})

test('a fresh stray HANDOFF-x.md does not stand in for a stale HANDOFF.md', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: STALE }, { files: { 'HANDOFF-current-new.md': FRESH } })
  expect((await $.tool.call(call('go'))).deny).toMatch(/\/lane\/\.claude\/HANDOFF\.md was last written 45 min ago/)
})

test('a fresh archive does not count', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { files: { 'HANDOFF-a.md': STALE, 'HANDOFF-archive.md': NOW } })
  expect((await $.tool.call(call('go'))).deny).toMatch(/HANDOFF-a\.md was last written 45 min ago/)
})

test('the nearest dir with a handoff wins over a fresher one in the project root', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: STALE }, { rootFiles: { 'HANDOFF.md': FRESH } })
  expect((await $.tool.call(call('go'))).deny).toMatch(/\/lane\/\.claude\/HANDOFF\.md/)
})

test('with no handoff in cwd, the project root is read', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, null, { rootFiles: { 'HANDOFF.md': FRESH } })
  expect((await $.tool.call(call('go'))).deny).toBeUndefined()
})

test('a fresh handoff queues /clear, then the resume prompt, after the turn', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, { mtimeMs: NOW - 60_000 })
  const ran = await $.tool.call(call('Pick up ticket:ENG-142.'))
  expect(ran.deny).toBeUndefined()
  expect(String(ran.result)).toMatch(/Fresh start queued/)
  // Nothing runs inside the tool call's own dispatch.
  expect(log.commands).toEqual([])
  await clock.advance(1_000)
  expect(log.commands).toEqual(['clear', 'mcp reconnect grayboard'])
  expect(log.prompts).toEqual(['Pick up ticket:ENG-142.'])
})

test('a failed reconnect still submits the resume prompt', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, { mtimeMs: NOW }, { failMcp: true })
  await $.tool.call(call('go'))
  await clock.advance(1_000)
  expect(log.commands).toEqual(['clear'])
  expect(log.prompts).toEqual(['go'])
  expect(log.toasts.join(' ')).toMatch(/reconnect grayboard failed/)
})

test('no resume text falls back to the default prompt', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, { mtimeMs: NOW })
  await $.tool.call(call())
  await clock.advance(1_000)
  expect(log.prompts).toEqual(['Resume from the handoff above.'])
})

test('a subagent cannot start fresh', async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW })
  const ran = await $.tool.call({ tool: TOOL, resume: 'x', agentId: 'sub-1' } as never)
  expect(ran.deny).toMatch(/main session/)
})

test('at session start, a dead grayboard server is reconnected after the probe delay', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, null, { mcpDown: true })
  await $.session.start({ cwd: '/lane', surface: 'terminal', isInteractive: true })
  expect(log.commands).toEqual([])
  await clock.advance(5_000)
  expect(log.commands).toEqual(['mcp reconnect grayboard'])
  expect(log.toasts.join(' ')).toMatch(/grayboard probe failed, reconnecting: \S/)
  expect(log.prompts).toEqual([])
})

test('at session start, a live grayboard server is left alone', async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, null)
  await $.session.start({ cwd: '/lane', surface: 'terminal', isInteractive: true })
  await clock.advance(5_000)
  expect(log.commands).toEqual([])
})

const say = (text: string, agentId?: string) =>
  ({
    message: { type: "assistant", role: "assistant", content: [{ type: "text", text }] },
    door: "response",
    origin: { kind: "model", model: "m" },
    uuid: `u-${text.length}`,
    ...(agentId === undefined ? {} : { agentId }),
  }) as never
const REPORT = "one\ntwo\nthree\nfour"

test("a clear inside 2 minutes of more than 3 lines is refused; nothing queued; it goes once the time passes", async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  const log = engine(on, { mtimeMs: NOW })
  await $.session.append(say(REPORT))
  await clock.advance(60_000)
  const ran = await $.tool.call(call("go"))
  expect(ran.deny).toMatch(/more than 3 lines/)
  expect(ran.deny).toMatch(/sleep 60/)
  await clock.advance(5_000)
  expect(log.commands).toEqual([])
  await clock.advance(55_000)
  expect((await $.tool.call(call("go"))).deny).toBeUndefined()
})

test("one long paragraph counts by the rows it fills, not its one newline-free line", async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW })
  await $.session.append(say("x".repeat(301)))
  expect((await $.tool.call(call("go"))).deny).toMatch(/more than 3 lines/)
})

test("3 lines or fewer, blank lines not counted, do not hold the clear", async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW })
  await $.session.append(say("one\n\ntwo\n\nthree"))
  expect((await $.tool.call(call("go"))).deny).toBeUndefined()
})

test("a subagent's text is not on the screen and does not hold the clear", async ($, on) => {
  mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW })
  await $.session.append(say(REPORT, "a1"))
  expect((await $.tool.call(call("go"))).deny).toBeUndefined()
})

test("a new long text restarts the wait", async ($, on) => {
  const clock = mock.clock(on, { now: NOW })
  engine(on, { mtimeMs: NOW })
  await $.session.append(say(REPORT))
  await clock.advance(100_000)
  await $.session.append(say(REPORT))
  await clock.advance(30_000)
  expect((await $.tool.call(call("go"))).deny).toMatch(/sleep 90/)
})
