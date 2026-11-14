# PM digest

Run by the PM session's scheduled jobs (e.g. CronCreate at __DIGEST_TIMES__). No subagents; keep it lean.

1. Run `dm_inbox` and `ListAgents`, then `bin/lane ls`. Read each lane pane's tail with `tmux capture-pane -p -t <pane> -S -60`.
2. Plan usage (from `/usage` in each account): report each account's weekly percent and reset time against an even daily pace (100/7 points a day per account). Say which account lanes should fill next; move lanes (wrap, then `lane up --config-dir`) when one passes ~90%.
3. Query the tracker (__TRACKER__) for open tickets in the top work-order buckets; in the evening, also list tickets closed today.
4. Calendar for the next 36 h: flag external commitments (demos, releases) and propose a freeze window.
5. Evening: count lines in `${CLAUDE_CONFIG_DIR:-~/.claude}/guard-bounces/<UTC date>.jsonl` (each account's config dir; files roll over at UTC midnight, so read yesterday's too) since the last digest and read their `command` and `reason`. The same shape bouncing repeatedly is a guard false positive to fix; a rewrite that looks built to get past the guard goes to __HUMAN__.
6. Send ONE `dm_send(to="__HUMAN_HANDLE__")`: usage and pace, open decisions, a one-liner per lane, calendar items. Evening adds what landed today and the overnight plan.
7. Rewrite CURRENT in `.claude/HANDOFF.md`.

Anything that may be a security event (new sign-in, credential alert, billing anomaly) goes to __HUMAN__ as its OWN message the moment it is seen, never as a digest line.
