#!/usr/bin/env bash
# PreToolUse guard for Bash, Write and Edit. Reads rules from $WORKSPACE_ROOT/hooks/guard-rules.tsv:
#   verdict<TAB>tool-regex<TAB>input-regex<TAB>reason
# verdict is ask or deny; tool-regex matches the tool name (Bash, Write, Edit, ...); input-regex is an extended regex
# matched against the command (Bash) or the file_path (Write/Edit). First matching rule wins. No match: no output,
# so the normal permission flow decides.
#
# Design rule: each rule names a REALISTIC HONEST ACCIDENT (a prod deploy, a prod DB/cluster write, a secret printed,
# money spent, a write to a startup file that every future session loads). Do not add rules against crafted shell
# tricks (eval, base64, variable indirection) an honest agent never writes: they cost false positives on every honest
# command and stop nobody. Every ask/deny writes one JSON line to $GUARD_LOG_DIR so false positives can be counted.
set -euo pipefail
WS=${WORKSPACE_ROOT:-$HOME/workspace}
RULES=${GUARD_RULES:-$WS/hooks/guard-rules.tsv}
LOG_DIR=${GUARD_LOG_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}/guard-bounces}
[[ -f $RULES ]] || exit 0

input=$(cat)
tool=$(jq -r '.tool_name // ""' <<<"$input")
case $tool in
  Bash) subject=$(jq -r '.tool_input.command // ""' <<<"$input") ;;
  Write|Edit|MultiEdit|NotebookEdit) subject=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // ""' <<<"$input") ;;
  *) exit 0 ;;
esac

while IFS=$'\t' read -r verdict toolre re reason; do
  [[ -z $verdict || $verdict == \#* ]] && continue
  [[ $tool =~ ^($toolre)$ ]] || continue
  if grep -qE -- "$re" <<<"$subject"; then
    mkdir -p "$LOG_DIR"
    jq -nc --arg t "$tool" --arg s "$subject" --arg v "$verdict" --arg r "$reason" --arg cwd "$(jq -r '.cwd // ""' <<<"$input")" \
      '{ts: (now|todate), tool: $t, verdict: $v, reason: $r, cwd: $cwd, command: $s}' >>"$LOG_DIR/$(date -u +%F).jsonl"
    jq -n --arg v "$verdict" --arg r "guard: $reason" \
      '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: $v, permissionDecisionReason: $r}}'
    exit 0
  fi
done <"$RULES"
exit 0
