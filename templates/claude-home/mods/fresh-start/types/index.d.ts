export type EpochMs = number

declare module 'claude-code' {
  interface PluginState {
    'fresh-start': { lastDumpAt: EpochMs }
  }
}
