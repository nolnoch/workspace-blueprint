export type Watch = {
  /** Main-loop context tokens at the last main-loop tool call. */
  tokens: number
  /** Context tokens when the handoff's mtime last changed (0 = not since session start, /clear or compaction). */
  writtenAt: number
  /** The handoff's mtime when last seen; null until first found. */
  mtimeMs: number | null
  /** Main-loop tool calls since the last reminder. */
  sinceNag: number
}

declare module 'claude-code' {
  interface PluginState {
    'context-watch': { watch: Watch }
  }
}
