# Reference implementation map

Each pattern in BLUEPRINT.md, and the file in the reference workspace repo (paths from its root) that shows it in production use. The reference repo is private: use this map only if the human has given you a checkout of it, and otherwise work from the templates alone; they are complete without it. The templates here are generalized from these; read the reference when a template leaves a question open. The reference's product rules (its domain, people, buckets, tickets) are not method; see BLUEPRINT.md section 5.

| Pattern | Template here | Reference file | What to look at |
|---|---|---|---|
| Workspace layout, allowlist gitignore, bootstrap | `templates/gitignore`, BLUEPRINT §2 | `README.md`, `.gitignore`, `bootstrap.sh` | How product repos sit as ignored siblings; what bootstrap clones and links. |
| Workspace CLAUDE.md as cited one-liners | `templates/CLAUDE.md` | `CLAUDE.md` | One line per rule ending `[D-xxxx]`; `@knowledge/ACTIVE.md` include. |
| Knowledge bundle and CLI | `templates/bin/knowledge`, `templates/knowledge/` | `claude-home/bin/knowledge`, `knowledge/README.md`, `knowledge/directives/`, `knowledge/decisions/` | Record frontmatter, supersession pairs, ACTIVE budget lint, recall, extract. |
| Why the knowledge system looks this way | BLUEPRINT invariants 1–2 | `claude-home/docs/knowledge-system/README.md` | The failure it replaced, research constraints, measured before/after, adoption steps, limits. |
| PM SessionStart rules load | `templates/.claude/settings.json` | `.claude/settings.json` | `knowledge check --hook session-start` with a loud failure fallback. |
| PM digest | `templates/.claude/pm-digest.md` | `.claude/pm-digest.md` | Usage pacing, tracker query, guard-bounce count, single DM, security events as their own DM. |
| Lane script | `templates/bin/lane` | `dotfiles/bin/lane` | Worktree under `.lanes/`, anchor fast-forward, per-machine file links, tmux pane tags, `--account`, handoff-age check on `down`, `prune`. |
| Lane watch (dialogs, idle, exited lanes) | `templates/bin/dialogwatch`, `templates/bin/idlewatch` | `claude-home/bin/dialogwatch`, `claude-home/bin/idlewatch`, `dotfiles/bin/lane-watch` | The templates are the first two made workspace-relative; `lane-watch` (long turns, context size, unsent input, per-account plan usage through a multi-account helper) is not templated, and its exited-lane check became idlewatch's `GONE`. |
| PM dialog answering | `templates/bin/pm-answer` | `claude-home/bin/pm-answer` | Checks the dialog text against what's expected, refuses "don't ask again", logs pane text. The template adds the same-workspace check and builds its decline prefix from `.lane.conf`. |
| tmux config, pane grid, pane memory cap | `templates/dotfiles/` | `dotfiles/tmux.conf`, `dotfiles/tmux/grid.sh`, `dotfiles/systemd/tmux-spawn-.scope.d/50-memory.conf` | Same bindings and options. The template's comments are terminal-neutral, `grid.sh` also runs on bash 3.2, and the cap is 40% of RAM instead of a fixed 12 GB. |
| Multiple plan accounts | `lane up --config-dir` | `claude-home/bin/claude-acct` | `CLAUDE_CONFIG_DIR` per account; usage read per account. |
| User settings and hooks wiring | `templates/claude-home/settings.json` | `claude-home/settings.json` | Hook events and matchers, plugin dirs, survey off. |
| User CLAUDE.md (human prefs) | `templates/claude-home/CLAUDE.md` | `claude-home/CLAUDE.md` | Candor, verify-don't-assume, command-output hygiene, model and advisor budget. |
| Handoff injection | `templates/hooks/inject-handoff.sh` | `claude-home/hooks/inject-handoff.sh` | Marker found at line start; output capped. |
| Stall-on-intent Stop hook | `templates/hooks/intent-stall-guard.sh` | `claude-home/hooks/intent-stall-guard.sh` | What counts as a statement of intent. |
| Symlink health | (not templated) | `claude-home/hooks/check-links.sh` | SessionStart check that managed files are still symlinks into the repo. |
| Guards | `templates/hooks/guard.sh`, `guard-rules.tsv` | `claude-home/mods/prod-target-guard/`, `claude-home/mods/worktree-git-guard/` | The reference implements guards as mods with ASKED/DENIED test suites and cwd scoping; the template is a simpler TSV hook. |
| Context watch and fresh start | `templates/claude-home/mods/context-watch`, `fresh-start` | `claude-home/mods/context-watch/`, `claude-home/mods/fresh-start/` | Token threshold reminder; `/clear` + resume with a 20-minute handoff freshness check. |
| Handoff skill | `templates/claude-home/skills/handoff/SKILL.md` | `claude-home/skills/handoff/SKILL.md` | When to rewrite, layout, marker rules, archive. |
| Ticket lifecycle (audit, close) | (not templated) | `claude-home/skills/audit-spec/`, `claude-home/skills/close-spec/`, `claude-home/skills/lifecycle-profile.md` | Isolated-auditor close review, acceptance re-read, deferrals named. |
| Model-spend measurement | BLUEPRINT §6.8 | `claude-home/docs/usage/2026-11-02-model-spend/` | How the cost numbers were measured from transcripts. |
| Host (AWS) | `templates/devbox/aws/`, BLUEPRINT phase H | (in one of the reference's product repos, not the workspace repo) | The module is that root generalized: network and lane-policy hooks added, names derived from `name`. |
| Bus check | `templates/checks/bus-dm-check.py` | (none; written for this blueprint) | Drives two `grayboard mcp` processes over stdio. |
