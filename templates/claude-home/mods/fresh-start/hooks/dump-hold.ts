import type { EngineInterface } from 'claude-code'

// A /clear wipes the screen, so a report written just before fresh_start flashes
// and disappears before the human can read it. Each main-thread response block longer
// than MAX_LINES stamps the time, and fresh_start is refused until HOLD_MS after
// the newest stamp. It lives in $.state because a hot reload drops module variables.

export const HOLD_MS = 2 * 60_000
const MAX_LINES = 3
// The pane's real width isn't known here. A paragraph is one long line in the text
// but fills many rows on screen, so count rows at a typical pane width.
const WRAP_COLUMNS = 100

const lastDumpAt = { plugin: 'fresh-start', key: 'lastDumpAt' } as const

// Rows the text fills on screen, not counting blank lines.
export function screenLines(text: string): number {
  let rows = 0
  for (const line of text.split('\n')) {
    if (line.trim() !== '') rows += Math.ceil(line.length / WRAP_COLUMNS)
  }
  return rows
}

export async function recordIfDump($: EngineInterface, content: unknown): Promise<void> {
  if (!Array.isArray(content)) return
  for (const block of content as { type?: unknown; text?: unknown }[]) {
    if (block.type === 'text' && typeof block.text === 'string' && screenLines(block.text) > MAX_LINES) {
      await $.state.set(lastDumpAt, await $.clock.now())
      return
    }
  }
}

// Milliseconds fresh_start must still wait; 0 when it may go.
export async function holdRemainingMs($: EngineInterface): Promise<number> {
  const { value } = await $.state.get(lastDumpAt)
  if (value === undefined) return 0
  return Math.max(0, value + HOLD_MS - (await $.clock.now()))
}
