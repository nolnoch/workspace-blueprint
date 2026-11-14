#!/usr/bin/env bash
# SessionStart (clear|compact): re-inject the lane's current handoff section so a
# cleared or auto-compacted session resumes from the curated HANDOFF, not memory.
#
# Handoff discovery: HANDOFF*.md in <cwd>/.claude/, else <project>/.claude/ (cwd from
# the hook's stdin JSON, so a session inside a worktree finds only its own file).
# Only the text above the first "<!-- END CURRENT -->" line is printed; files
# without the marker are truncated at MAX_CHARS. Hook stdout is capped at 10K chars.
set -u
MAX_CHARS=8000

input=$(cat)
cwd=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("cwd",""))' 2>/dev/null)
source=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("source",""))' 2>/dev/null)

handoffs=()
for dir in "$cwd" "${CLAUDE_PROJECT_DIR:-}"; do
  [ -n "$dir" ] && [ -d "$dir/.claude" ] || continue
  for f in "$dir"/.claude/HANDOFF*.md; do
    [ -f "$f" ] || continue
    case "$f" in *archive*) continue ;; esac
    handoffs+=("$(realpath "$f")")
  done
  [ ${#handoffs[@]} -gt 0 ] && break   # nearest dir wins: a worktree lane sees only its own handoff
done
[ ${#handoffs[@]} -eq 0 ] && exit 0
uniq=()   # dedupe without mapfile (macOS ships bash 3.2)
while IFS= read -r f; do uniq+=("$f"); done < <(printf '%s\n' "${handoffs[@]}" | awk '!seen[$0]++')
handoffs=("${uniq[@]}")

echo "Session ${source:-restarted}: lane handoff(s) found. If you are resuming the lane named in a handoff's title, its CURRENT section is below. The full file is at the path shown; older history is in HANDOFF-archive.md beside it. Ignore any handoff whose lane is not yours."
for f in "${handoffs[@]}"; do
  echo
  echo "===== $f ====="
  if grep -q '^<!-- END CURRENT -->' "$f"; then
    sed '/^<!-- END CURRENT -->/q' "$f" | sed '$d' | head -c "$MAX_CHARS"
  else
    head -c "$MAX_CHARS" "$f"
    echo
    echo "[truncated at $MAX_CHARS chars: no <!-- END CURRENT --> marker. Read the file for the rest.]"
  fi
done
exit 0
