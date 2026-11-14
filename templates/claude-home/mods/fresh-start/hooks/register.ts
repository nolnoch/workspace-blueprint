import type { EngineInterface, Register, ToolSpec } from 'claude-code'
import { holdRemainingMs, recordIfDump } from './dump-hold'
import { findHandoff } from './handoff'

// fresh-start: lets the model end its own context. After it rewrites the lane's
// HANDOFF CURRENT section it calls `fresh_start`; once the turn ends the mod runs
// /clear (the SessionStart:clear hook re-injects the handoff), reconnects the
// grayboard MCP server, and submits the resume prompt as the new conversation's
// first user turn.

const TOOL = 'fresh_start'
const PLUGIN = 'fresh-start'
const MAX_HANDOFF_AGE_MS = 20 * 60_000
const DEFAULT_RESUME = 'Resume from the handoff above.'

const spec: ToolSpec = {
  name: TOOL,
  description:
    'End this conversation and start a fresh one from the lane handoff: runs /clear when this turn ends, ' +
    'then submits `resume` (default: "Resume from the handoff above.") as the first prompt. Refused unless ' +
    '.claude/HANDOFF.md (with none, the newest HANDOFF*.md) was written in the last 20 minutes, so rewrite its CURRENT section first. ' +
    'Also refused for 2 minutes after you write more than 3 lines of text, so the person can read it before the screen clears. ' +
    'Reply to any bus message you acted on first: the inbox re-lists it after the clear. ' +
    'After calling it, end the turn at once with no further tool calls.',
  isDeferred: false,
  inputSchema: {
    type: 'object',
    properties: {
      resume: { type: 'string', description: 'The first prompt of the new conversation.' },
    },
  },
}

// MCP servers reconnected after /clear. A session started with `claude
// --worktree` loads the main checkout's .mcp.json, then moves its root into the
// worktree; at /clear Claude Code (2.1.302) marks that server "declared under a
// previous workspace root", stops it and never restarts it. Elsewhere the
// reconnect is a harmless second restart.
const RECONNECT = ['grayboard']
// `claude --worktree` also kills the server 0.4s after its first connect, before
// any /clear. Probe once the session has settled; reconnect only when the probe
// fails, and toast the failure's reason. (session.start fires once per
// process, not after /clear: the post-clear path above covers that.)
const STARTUP_PROBE_MS = 5_000
const PROBE_TOOL = 'claim_list'

async function reconnectIfDown($: EngineInterface): Promise<void> {
  for (const server of RECONNECT) {
    try {
      await $.mcp.call(server, PROBE_TOOL, {})
      continue // answered, error or not: the server is connected
    } catch (err) {
      // not connected, not declared here, or refused by a permission check: say which,
      // so a refusal never again passes for a dead server
      $.ui.toast(`${PLUGIN}: ${server} probe failed, reconnecting: ${err instanceof Error ? err.message : String(err)}`, { timeoutMs: 15_000 })
    }
    try {
      await $.command.run({ command: 'mcp', args: `reconnect ${server}` })
    } catch {
      // unknown command or a host limit: nothing to restore
    }
  }
}

// Runs in a clock dispatch of its own: `command.run` rejects inside a hook the
// turn waits on, and both calls queue until the session is idle anyway.
async function freshStart($: EngineInterface, resume: string): Promise<void> {
  try {
    await $.command.run({ command: 'clear' })
    for (const server of RECONNECT) {
      try {
        await $.command.run({ command: 'mcp', args: `reconnect ${server}` })
      } catch (err) {
        $.ui.toast(`${PLUGIN}: /mcp reconnect ${server} failed: ${err instanceof Error ? err.message : String(err)}`, { timeoutMs: 15_000 })
      }
    }
    await $.tool.register(spec) // the registry may not survive /clear; re-registering replaces
    await $.prompt.submit({ text: resume, asUser: true })
  } catch (err) {
    $.ui.toast(`${PLUGIN}: failed: ${err instanceof Error ? err.message : String(err)}`, { timeoutMs: 15_000 })
  }
}

export const register: Register = on => {
  on('session.start', ($, e, next) => {
    if (e.isInteractive) {
      $.clock.after(STARTUP_PROBE_MS, () => {
        void reconnectIfDown($)
      })
    }
    return $.tool.register(spec).then(() => next(e))
  })

  on('session.append', { door: 'response' }, async ($, e, next) => {
    if (e.agentId === undefined) await recordIfDump($, e.message.content)
    return next(e)
  })

  on('tool.call', { tool: `mcp__${PLUGIN}__${TOOL}` }, async ($, e) => {
    if (e.agentId !== undefined) {
      return { deny: `${PLUGIN}: only the main session can start fresh.` }
    }
    const handoff = await findHandoff($)
    if (handoff === null) {
      return { deny: `${PLUGIN}: no HANDOFF*.md under .claude/ here. Write the handoff first.` }
    }
    const age = (await $.clock.now()) - handoff.mtimeMs
    if (age > MAX_HANDOFF_AGE_MS) {
      const min = Math.round(age / 60_000)
      return { deny: `${PLUGIN}: ${handoff.path} was last written ${min} min ago. Rewrite its CURRENT section, then call again.` }
    }
    const hold = await holdRemainingMs($)
    if (hold > 0) {
      const seconds = Math.ceil(hold / 1000)
      return {
        deny:
          `${PLUGIN}: you wrote more than 3 lines of text in the last 2 minutes, and a clear now would wipe it before it can be read. ` +
          `Call again in ${seconds} s: run \`sleep ${seconds}\` as a background Bash command, which wakes you when it exits, and end the turn. ` +
          'Keep any text you write before the retry to 3 lines or fewer, or the wait restarts.',
      }
    }
    const given = (e as { resume?: unknown }).resume
    const resume = typeof given === 'string' && given.trim() !== '' ? given.trim() : DEFAULT_RESUME
    $.clock.after(500, () => {
      void freshStart($, resume)
    })
    return {
      result:
        `Fresh start queued: /clear runs when this turn ends, then "${resume}" is submitted as the first prompt. ` +
        'End this turn now with no further tool calls.',
    }
  }).catch(($, e, next) => (next.called ? next(e) : { deny: `${PLUGIN}: its guard failed; nothing was queued.` }))
}
