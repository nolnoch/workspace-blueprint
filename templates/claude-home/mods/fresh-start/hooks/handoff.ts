import type { EngineInterface } from 'claude-code'

// The handoff a session's checks read. The dir is the nearest of <cwd>/.claude/ and
// <project root>/.claude/ holding any HANDOFF*.md (not *archive*). In it, HANDOFF.md when
// it exists: that's where a lane's state lives (D-0058), so a fresh stray must not let a
// lane wrap on a stale CURRENT. Otherwise the most recently modified, since a folder of
// named files, such as ~/dev/grayboard/.claude, asks only whether one was written just
// now; in such a folder two agents share, a peer's fresh write answers yes.
// ~/.claude/hooks/inject-handoff.sh searches the same dirs and injects every file.
//
// Identical in fresh-start and context-watch: the engine refuses an import from outside
// a plugin's folder. bootstrap.sh check compares the copies.

export type HandoffFile = { path: string; mtimeMs: number }

export async function findHandoff($: EngineInterface): Promise<HandoffFile | null> {
  for (const dir of [await $.session.cwd(), await $.session.root()]) {
    let entries
    try {
      entries = await $.fs.list(`${dir}/.claude`)
    } catch {
      continue
    }
    const files = entries
      .filter(f => f.kind === 'file' && /^HANDOFF.*\.md$/.test(f.name) && !f.name.includes('archive'))
      .sort((a, b) => b.mtimeMs - a.mtimeMs || a.name.localeCompare(b.name))
    const file = files.find(f => f.name === 'HANDOFF.md') ?? files[0]
    if (file !== undefined) {
      return { path: `${dir}/.claude/${file.name}`, mtimeMs: file.mtimeMs }
    }
  }
  return null
}
