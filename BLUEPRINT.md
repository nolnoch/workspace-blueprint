# Multi-lane Claude Code workspace: blueprint

**Audience:** a Claude Code agent asked to set up this workspace for a human. Read this file end to end before acting. Build phase by phase (section 3); each phase has preconditions, steps and a check you run. Ask the must-ask questions (section 4) before phase 1, and don't guess their answers.

**What you are building.** One human directs several long-running Claude Code sessions ("lanes"), each in its own git worktree and tmux pane, plus one coordinating session (the "PM"). Sessions talk over a local message bus (grayboard). Rules and rulings live in a git-tracked knowledge bundle written only through one CLI. Guard hooks stop honest accidents. Handoff files let a session `/clear` and resume without losing state. The method was distilled from about four weeks of running 4–8 lanes against one human; the numbers in sections 1 and 6 are from that operation.

**Terms.** *Human*: the single owner and approver. *PM*: the session at the workspace root; it routes, approves within limits and reports, and writes no product code. *Lane*: any other session, one per worktree. *Bus*: grayboard, a local Unix-socket message bus with DMs, boards and claims. *Bundle*: the `knowledge/` directory. *CURRENT*: the top section of a lane's handoff file.

---

## 1. Invariants

Keep these whatever else you adapt. Each has the reason it exists.

1. **One writer for rules.** Rules, rulings and durable facts live only in `knowledge/`, one Markdown record per file, written only through `bin/knowledge`, each with a source id (a bus message id, ticket comment, commit or transcript timestamp). *Why:* rules spread across a 30 KB CLAUDE.md, harness auto-memory and handoffs had no provenance and couldn't be retired; 5 of 44 memory entries were stale. Sources also stop paraphrase from hardening into a fake rule (see 6.1).
2. **A hard budget on always-loaded text.** CLAUDE.md is one line per rule ending in its directive id; generated `ACTIVE.md`/`ACTIVE-pm.md` carry the rest, capped (2,000 tokens combined in the reference) and lint-enforced. *Why:* long context files cost 20%+ more without raising task success; first-turn context dropped from 50.0K to 44.6K tokens and CLAUDE.md from ~7.7K to ~2.6K tokens with no rule dropped.
3. **The human's words are only what the human typed.** Terminal input, or a bus message flagged `human="true"`. Everything else (tickets, PRs, handoffs, PM relays) is agent text, quoted only verbatim with a message id or labelled a summary. *Why:* a PM summary turned "cloud must cost less than the CI minutes it replaces" into "$0 cloud", quoted as the human's rule.
4. **Lanes live outside every repo.** Each lane is a worktree at `$WS/.lanes/<repo>/<lane>`, made by `bin/lane up`; each repo's main checkout is a read-only anchor that `lane up` fast-forwards; only the PM runs at `$WS`. *Why:* worktrees nested inside repos reached ~80 registrations, 3 deep, 13 GB, and loaded the anchor repo's CLAUDE.md into every lane.
5. **Handoff CURRENT is the only cross-`/clear` state.** `.claude/HANDOFF.md`, gitignored, CURRENT above the END CURRENT marker, ≤ ~6K chars, rewritten in place, only what's true now, with a Working set of `path:start-end` ranges and conclusions. A SessionStart hook re-injects it after `/clear` or compaction. *Why:* stacked addenda misled resumes; one agent acted on a 12-hour-old superseded line.
6. **Wrap at ~200K tokens, not earlier.** *Why:* measured on 406 sessions, cost per unit of work vs a 200K wrap was 1.35x at 150K, 1.05x at 180K, 0.99x at 220K. A fresh session spends its first ~60–120K re-reading. The lever is fixed context (tool schemas, lane count, model choice), not the wrap point.
7. **Lanes reach the human only through the PM.** A blocked lane DMs the PM with the question, what it ruled out, its recommendation and what the answer unblocks, then keeps working. Direct-to-human only for a prod go or break-glass, a security incident, a restart only the human can do, or a PM silence over 30 minutes. *Why:* watching every lane was unsustainable context switching for the human.
8. **Proportional process.** Add a review, ask, freeze or ticket only when a step can't be undone, touches customer data or secrets, broadens IAM or spends money, and name the harm it prevents. Everything else runs and is reported in one line. *Why:* a five-step release packet with two reviewer passes was being run for a prod with no customers; six guard tickets merged in one day.
9. **Guards target honest accidents, not crafted tricks.** Test them against commands a lane would plausibly write; an exotic bypass is a one-line note, never a ticket. *Why:* each exotic-bypass review round cost ~120K tokens; 19 open guard tickets and a third of a platform backlog were "agents guarding against agents".
10. **Approvals are machine checks, not human stamps.** Never design an approval that assumes the human can vet a dense agent command; dialogs are friction. Put correctness in machine steps (a fresh reviewer agent, a match against an approved sha), and ask the human for intent in plain language. *Why:* the human had to click an apply prompt after already saying go; lanes stalled on prompts nobody watched.
11. **No spend without the human.** Anything that costs money (API evals, cloud resources, LLM-driven tests) starts only after the human has a per-run and total estimate priced from a measured run. A lane that finds an automatic spend path turns it off on dev first, then reports. *Why:* dev evals spent $153 in two days on a $20 prepaid balance.
12. **Never end a turn on a statement of intent.** Make the next tool call or name the blocker. *Why:* "I'll now do X" followed by stopping stalls unattended lanes; a Stop hook enforces it.
13. **Transcripts stay on the box.** Set `CLAUDE_CODE_DISABLE_FEEDBACK_SURVEY=1` globally; keep transcript extracts gitignored. *Why:* the survey uploads full transcripts and subagent logs; customer data will flow through them.

---

## 2. Components and contracts

Layout (`$WS` = the workspace repo checkout; product repos are gitignored sibling clones inside it, never submodules):

```
$WS/                         workspace repo (allowlist .gitignore)
  HANDOFF.md.template        seed for each lane's .claude/HANDOFF.md
  CLAUDE.md                  one-line rules, each ending [D-xxxx]; @knowledge/ACTIVE.md
  knowledge/                 the bundle (directives/ decisions/ entities/ concepts/ + generated ACTIVE*.md, indexes)
  bin/knowledge              the only writer of knowledge/
  bin/lane                   lane up|task|down|ls
  bin/dialogwatch            PM: one line per new lane permission dialog
  bin/idlewatch              PM: one line per idle or exited lane
  bin/pm-answer              PM: answers a lane dialog Yes or No, checked and logged
  bin/bootstrap-grayboard.sh install + register the bus
  hooks/                     guard.sh + guard-rules.tsv, inject-handoff.sh, intent-stall-guard.sh
  checks/bus-dm-check.py     bus round-trip check
  claude-home/               settings.json, CLAUDE.md, mods/, skills/ (symlinked into ~/.claude)
  dotfiles/                  tmux.conf, tmux/grid.sh, systemd/ pane memory cap (symlinked into ~)
  .claude/settings.json      PM-only: SessionStart loads ACTIVE-pm.md
  .claude/pm-digest.md       PM digest procedure
  .lane.conf                 per machine (gitignored); see .lane.conf.example
  <product-repo>/            read-only anchor checkout
  .lanes/<repo>/<lane>/      lane worktrees (gitignored)
  infra/devbox/              optional: the host's Terraform root (phase H); state never committed
```

| Component | Template | Contract |
|---|---|---|
| Knowledge CLI | `templates/bin/knowledge` | `add`, `supersede`, `deprecate`, `bump`, `retrigger`, `index`, `lint`, `recall`, `check --hook <event>`, `extract`, `commit`. Every directive and decision has a source; source kinds are fixed in the CLI: `gb:<msg id>`, `jira:<key>[#comment]`, `commit:<sha>`, `transcript:<session>[@<time>]`, `terminal:<date>[@<session>]`. Supersession sets both directions; never deletes (deprecate and link forward). `index` regenerates indexes and ACTIVE files and warns when an ACTIVE file is over budget; `lint` fails on it. `config.json` `hook_mode` is `log` (trigger hits logged, nothing blocked) until a readout justifies `enforce`. `check --hook session-start` prints ACTIVE-pm.md for the PM. Bundle root: `$KNOWLEDGE_ROOT`, else `<bin>/../knowledge`. |
| Record types | `templates/knowledge/` | **Directive** (rule, why, apply-when, triggers, source). **Decision** (the human's verbatim ruling, context, effect, source, `decided_at`, optional `stale_after`). **Entity** (a durable fact about a service, lane or account). **Concept** (domain background, loaded on demand: index first, then the one concept). |
| Lane script | `templates/bin/lane` | `lane up NAME REPO` makes `$WS/.lanes/REPO/NAME` on branch `worktree-NAME`, fast-forwards the anchor, links per-machine files, seeds `.claude/HANDOFF.md` from `$WS/HANDOFF.md.template` (and excludes `.claude/HANDOFF*.md` in the repo's `info/exclude`), launches `claude` in a tmux pane tagged `@lane=NAME` and `@lane_ws=$WS` (one tmux server can host several workspaces; `ls` and `down` filter on both) with `BUS_IDENTITY=<short>-NAME`. `--no-launch` prints the command instead. `lane down` refuses unless the lane's handoff was written in the last 20 minutes. Config from `$WS/.lane.conf`. |
| Lane watch and dialog answers | `templates/bin/dialogwatch`, `idlewatch`, `pm-answer` | The PM arms `dialogwatch` and `idlewatch` under its Monitor tool; each stdout line is an event. `DIALOG <lane> <pane>`: a lane waits on a permission dialog. `DIALOG-PM <pane>`: one in the PM's own pane, which only the human can answer. `IDLE <lane> <pane> …`: idle at the prompt past `--idle` minutes (`--bg-idle` with background work), unless its last words name a bus claim another session holds. `GONE <lane> <pane>`: claude exited. `--once` prints every lane's state and exits. `pm-answer PANE CHOICE EXPECT REASON` answers only an option reading exactly `Yes` or `No` (never a standing rule or mode switch), only in a lane pane of this workspace and never the caller's own. It requires EXPECT in the dialog, re-checks the screen before each key, and declines through the `Tab to amend` field with feedback starting `PM (<PM_HANDLE>), not <HUMAN_NAME>, declined this:`. On a failed check after a key went out it sends Esc, which never approves. It logs to `.claude/pm-answer.log`. Lanes are panes tagged `@lane_ws=$WS` or under `$WS/.lanes/`. They read the screen: the patterns were checked on Claude Code 2.1.339; re-check with `idlewatch --once` after an upgrade. Which dialogs the PM may answer is a `pm` directive, not the script's call. |
| Bus | grayboard (install via `bin/bootstrap-grayboard.sh VERSION`) | Local Unix socket, no network listener. DMs (`dm_send`, `dm_inbox`), boards, claims (`claim_take`/`claim_release`). Registered as a user-scope stdio MCP server. Pushes don't survive `/clear`: run `dm_inbox` after one. Because there is no network listener, a peer's request carries the human's authority (invariant 7 still routes asks to the human through the PM). |
| Guard | `templates/hooks/guard.sh` + `guard-rules.tsv` | PreToolUse on Bash/Write/Edit. Each TSV row is `verdict<TAB>tool-regex<TAB>input-regex<TAB>reason`; verdict `ask` or `deny`; the input regex matches the Bash command or the Write/Edit file path; first match wins; no match prints nothing. Every hit appends a JSON line to `${CLAUDE_CONFIG_DIR:-~/.claude}/guard-bounces/<UTC date>.jsonl` (override with `GUARD_LOG_DIR`) for the PM's evening count. Needs `jq`. Rows apply in every directory; if the human also runs unrelated projects on this host, scope prod rows by the hook input's `cwd` (the reference does; its unrelated projects kept hitting prod prompts). |
| Handoff | `templates/HANDOFF.md.template`, `hooks/inject-handoff.sh`, `claude-home/skills/handoff/` | The hook prints CURRENT (everything above the marker line, capped) on SessionStart `clear|compact`. The skill tells the agent when and how to rewrite it. |
| Stall guard | `templates/hooks/intent-stall-guard.sh` | Stop hook: blocks a turn whose last text announces work without a tool call. |
| Mods | `templates/claude-home/mods/context-watch`, `fresh-start` | context-watch adds a `[context-watch]` reminder to tool results past a token threshold. fresh-start exposes `fresh_start`, which runs `/clear` and submits a resume prompt, refusing a handoff older than 20 minutes. Loaded via `CLAUDE_CODE_PLUGIN_DIRS`. |
| tmux | `templates/dotfiles/` | `tmux.conf`: the terminal settings Claude Code needs (true color, Shift+Enter, notifications, fast Esc), mouse, 50K lines of history, pane titles. Prefix Ctrl+Space. Prefix then: `\|` split and re-form the grid; `-` stack a pane below and pin the layout; `=` re-grid and drop the pin; `g` grid menu (2, 3, 4 or 6 panes); `G` new window with 6 panes; `c` new window in the same directory; `r` reload. Alt+arrow moves between panes with no prefix. `tmux/grid.sh` lays panes out by count (up to 3 side by side, 4 as 2x2, 5 as 3 over 2, 6 as 3x2) and runs from hooks whenever a pane opens or closes, unless the window is pinned; it never closes a pane. `systemd/tmux-spawn-.scope.d/50-memory.conf` (Linux) caps each pane at 40% of RAM, so a runaway job dies in its own pane and leaves the claude session running. |
| Host (optional) | `templates/devbox/aws/` | Terraform module for one EC2 host per human: Session Manager only, no ingress; instance role assumes a lane role whose policy the org supplies (`lane_policy_json`, `lane_managed_policy_arns`); `network` attaches to an existing subnet or creates a one-AZ VPC (`egress` `public_ip` or `nat`); idle stop via a published metric and a CloudWatch stop action; DLM snapshots. Outputs `aws_config`, `ssh_config`, `operator_policy_json`, `lane_role_arn`, `security_group_id`. Phase H. |
| PM settings | `templates/.claude/settings.json`, `.claude/pm-digest.md` | Only the session at `$WS` loads these. Digests run on scheduled jobs inside the PM session. |

**Who reads what at startup.** Every session: user `CLAUDE.md` (human prefs), workspace `CLAUDE.md` + `ACTIVE.md`, the repo's CLAUDE.md (lanes only, from the worktree), CURRENT via the hook after `/clear`. The PM additionally gets `ACTIVE-pm.md` from its SessionStart hook.

---

## 3. Build phases

Run each phase's check before starting the next. `$WS` is the answer to must-ask 1 (an absolute path). Replace placeholders (`__NAME__`, listed with their files in section 4) as you copy; `git -C $WS grep -nE '__[A-Z][A-Z_]*__'` must print nothing at the end of phase 6.

If the workspace will run on a cloud host (must-ask 8), run phase H first, from the human's own machine; phases 0–7 then run on the host.

### Phase H: host (AWS)

One EC2 instance per human, reached only through AWS Systems Manager Session Manager, running every lane and the PM. The reference module is `templates/devbox/aws/`; its two examples are `examples/new-network` (an account with nothing to join) and `examples/existing-subnet` (beside existing infrastructure, with a cluster grant made in the calling root). It has been planned against a live account on provider 6.75.0, never applied from this repo; the design it generalizes has run daily on the reference host since October 2026.

**What the host must be, and why:**
- **No inbound access.** The security group has no ingress rules and the box needs no public port. Shells use `aws ssm start-session`; SSH (editor remotes, scp) tunnels through the `AWS-StartSSHSession` document from an `~/.ssh/config` ProxyCommand (module output `ssh_config`). Every session is authenticated by the operator's AWS identity and logged in CloudTrail. The box still needs outbound internet (packages, git, the model API, the AWS APIs, the SSM agent): a NAT route, or a public IPv4 address with zero ingress.
- **Two roles.** The instance role holds only what the host needs (`AmazonSSMManagedInstanceCore`, `PutMetricData` scoped to its own namespace) plus `sts:AssumeRole` on the lane role. The lane role trusts only the instance role and carries the org's lane read policy. Lanes use it through an `~/.aws/config` profile with `credential_source = Ec2InstanceMetadata` (output `aws_config`), so CloudTrail names the lane role, never a person, and a session lasts at most 1 h (role chaining; the CLI refreshes it). Grants outside IAM (a Kubernetes access entry, a security group rule on a private API endpoint) go in the calling root against outputs `lane_role_arn` and `security_group_id`.
- **IMDS hop limit 1, tokens required.** A container on a bridge network can't reach instance credentials, so it can't become the lane role. Host processes and `--network host` containers still can; don't run untrusted images that way.
- **Idle stop.** A one-minute timer on the box publishes `Idle`; a CloudWatch alarm stops the instance when it reads 1. Idle means: no Session Manager or SSH session, no 5-minute CPU average at or above 2%, and uptime, each for 2 h (all tunable). A second alarm fires when the box runs but the publisher is silent, since then nothing stops it. A stopped box bills only for its volume.
- **Overnight stop is a procedure, not a timer.** The PM winds lanes down at the human's evening boundary (each lane rewrites CURRENT and releases claims), then runs `sudo shutdown -h +15` on the box (cancel: `sudo shutdown -c`); the instance's shutdown behaviour is stop, so the volume stays. The human starts the box in the morning (`aws ec2 start-instances --instance-ids <id>`) and the PM brings lanes back. Idle stop is the backstop when nobody winds down. A scheduled hard stop would kill working lanes with no handoff; the module has none.
- **Termination protection on, AMI changes ignored.** The root volume is the workspace. A Canonical AMI refresh must never plan a replacement; OS updates happen on the box with apt. Daily DLM snapshots, 7 kept by default.

**Sizing (measured on the reference host; prices us-east-1 on-demand Linux, looked up 2026-12-04; look them up again).** About one vCPU and 2 GiB per concurrently busy lane, plus room for builds and tests. Four lanes on 4 vCPU / 16 GiB were CPU-bound (load 4.9, 9 GiB free). Six lanes on 8 vCPU / 32 GiB, measured over 8 days: on 6 days the box ran above 50% of 8 vCPU for 2–10 h, p95 busy 57–81%, 1-minute load peaks of 14–18. So: up to 3 lanes on 4 vCPU (`m8i.xlarge`, $0.2117/h), 4–6 lanes on 8 vCPU (`m8i.2xlarge`, $0.4234/h). Graviton (`m8g.xlarge` $0.1795/h, `m8g.2xlarge` $0.3590/h; set `architecture = "arm64"`) is ~15% cheaper if every tool and image the lanes use ships arm64. Storage: gp3 $0.08/GB-month (150 GB, the default, is $12/month, billed while stopped). Egress: a public IPv4 address is $0.005/h while running; a NAT gateway is $0.045/h (~$33/month, always on) plus $0.045/GB and its own address. At 13 h/day, 30 days: `m8i.xlarge` ~$83, `m8i.2xlarge` ~$165, plus storage and egress. Measure CPU (sysstat) for a week before resizing; a type change is a stop/start, not a rebuild.

- **Pre:** answers to must-ask 8 (all of it). The human has admin credentials in the target account on their own machine.
- **Steps:**
  1. On the human's machine, confirm `aws` (v2), the `session-manager-plugin` and `terraform` (look up the current release; 1.10 or later), and that `aws sts get-caller-identity` prints the intended account.
  2. Copy `templates/devbox/aws/` (without `examples/`) to `<root dir>/modules/devbox/` and the chosen example's `main.tf` to `<root dir>/main.tf`; set its `source = "./modules/devbox"`. `<root dir>` is must-ask 8.7's answer (default: `$WS/infra/devbox/`, committed after phase 1; `templates/gitignore` allowlists `infra/` and ignores state). Look up the latest AWS provider (`curl -s https://registry.terraform.io/v1/providers/hashicorp/aws | jq -r .version`) and pin `~> <major>.<minor>` in the root; the module accepts `>= 6.0, < 7.0`.
  3. Fill the root from the must-ask answers: region, `name` (unique per box in the account), `instance_type` and `architecture`, `network`, `lane_policy_json` and `lane_managed_policy_arns`, `ssh_public_keys`, `idle_stop`, `alarm_sns_topic_arn`, `snapshots`, the backend, and any grants outside IAM. Write the lane policy as a short list of statements, each a read the lanes need, scoped to named resources where the service allows; widen it later on evidence (an AccessDenied in CloudTrail), never in advance. Never give the lane role write access to IAM, secrets that aren't the lanes' own, or a production datastore.
  4. `terraform init`, `terraform plan`. Show the human the plan's resource list and a monthly estimate from the sizing prices above (instance hours at their expected hours a day, storage, egress). Apply only on their go (invariant 11; it also creates IAM roles). The human runs `terraform apply`, or tells you to.
  5. Attach output `operator_policy_json` to the principal of each person who operates the box (must-ask 8.6). It is IAM: the human decides who gets it.
  6. Connect: `aws ssm start-session --target <instance_id>` (the Ubuntu AMI ships the SSM agent). Create the human's login user, append output `aws_config` to that user's `~/.aws/config`, and put `export AWS_PROFILE=lane` in their shell profile. If `ssh_public_keys` is set, copy the AMI default user's `~/.ssh/authorized_keys` to the new user, and append output `ssh_config` (with `User` and `IdentityFile` filled) to the human's `~/.ssh/config`.
  7. Continue with phase 0 on the box.
- **Check:** on the box, as the human's user, `aws sts get-caller-identity` prints an `assumed-role/<lane role>/…` ARN. `aws ec2 describe-security-groups --group-ids <security_group_id> --query 'SecurityGroups[0].IpPermissions'` prints `[]`. `sudo env $(cat /etc/<name>-idle.env) STATE_DIRECTORY=/var/lib/<name>-idle /usr/bin/python3 /usr/local/libexec/<name>-idle --explain` prints `idle=0` with `ssm_session_workers` of at least 1 (the SSM association installs it within minutes of the first boot; `aws ssm describe-association-executions` shows it). If Docker is installed: `docker run --rm curlimages/curl -s -m 3 -X PUT http://169.254.169.254/latest/api/token -H 'X-aws-ec2-metadata-token-ttl-seconds: 60'` prints nothing and exits non-zero (IMDS unreachable from a bridged container). The alarm `<name>-idle-stop` is `OK` or `INSUFFICIENT_DATA`, never `ALARM`, while someone is connected.

### Phase 0: prerequisites
- **Pre:** the must-ask answers (section 4).
- **Steps:** confirm `git`, `tmux`, `claude` (2.1.323 or later; the templates were tested on 2.1.323, and the screen patterns in `bin/dialogwatch`, `idlewatch` and `pm-answer` on 2.1.339), `python3` (3.11+), `uv` (the knowledge CLI runs through `uv run --script`), `jq`, `gh` (release lookup), `curl` and `sha256sum` or `shasum` exist.
- **Check:** `for c in git tmux claude python3 uv jq gh curl; do command -v $c >/dev/null || echo MISSING $c; done; command -v sha256sum >/dev/null || command -v shasum >/dev/null || echo MISSING sha256sum; claude --version` prints only the version.

### Phase 1: workspace repo
- **Pre:** phase 0.
- **Steps:** `git init $WS`; copy `templates/gitignore` to `$WS/.gitignore`, `templates/HANDOFF.md.template` to `$WS/HANDOFF.md.template`, and `templates/CLAUDE.md`, `templates/bin/` (without `bin/tests/`), `templates/hooks/`, `templates/checks/`, `templates/claude-home/`, `templates/dotfiles/`, `templates/.claude/`, `templates/.lane.conf.example` to the same paths under `$WS`. Fill the placeholders in these files now, except `__GRAYBOARD_BIN__` (phase 3). Clone each product repo into `$WS/<name>` (they stay gitignored).
- **Check:** `git -C $WS status --porcelain` lists only allowlisted paths (HANDOFF.md.template among them); `git -C $WS check-ignore -q <product-repo>` succeeds for each product repo.

### Phase 2: knowledge bundle
- **Pre:** phase 1.
- **Steps:** copy `templates/knowledge/` to `$WS/knowledge/`. Fill `__SETUP_DATE__` (today, `YYYY-MM-DD`) and `__HUMAN_HANDLE__` in every file under it, then edit `knowledge/config.json` (`repo_scopes`). Run `$WS/bin/knowledge index` then `$WS/bin/knowledge lint`. Scope `claude-md` means "cited from CLAUDE.md": lint requires each `[D-xxxx]` in `$WS/CLAUDE.md` to be a stable `claude-md` directive, cited exactly once, and each `claude-md` directive to be cited. Migrate any existing rules: each becomes a directive with a source, and CLAUDE.md keeps one cited line per always-on rule. Record the human's rulings verbatim as decisions.
- **Check:** add a throwaway rule with every required flag: `$WS/bin/knowledge add directive --title 'Setup smoke' --description 'Setup smoke rule' --rule 'Setup smoke rule.' --why 'Proves the write path.' --apply-when 'Never; delete-me.' --trigger 'setup smoke' --source terminal:<today> --scope all-lanes --by lane:setup`; `$WS/bin/knowledge index` and `lint` exit 0 and `knowledge/ACTIVE.md` contains the new id; `$WS/bin/knowledge recall "setup smoke"` ranks it first. Then `$WS/bin/knowledge deprecate <id> --reason 'setup smoke' --by lane:setup`, `index`, `lint`, and `$WS/bin/knowledge commit -m 'Docs: knowledge bundle'`; commit the rest of the workspace.

### Phase 3: bus
- **Pre:** phase 1.
- **Steps:** look up the latest grayboard release (`gh release list -R nolnoch/grayboard -L 1`); run `$WS/bin/bootstrap-grayboard.sh <tag>`. It installs the binary and registers it with `claude mcp add --scope user`. Put the binary's absolute path into `__GRAYBOARD_BIN__` in `claude-home/settings.json` and commit it.
- **Check:** `python3 $WS/checks/bus-dm-check.py pm be-smoke --grayboard <absolute binary path>` ends with an `OK:` line: two `grayboard mcp` processes bind the handles, the first DMs the second, which reads it from `dm_inbox` and replies. The script strips `CLAUDE*`/`BUS_*` variables itself, so it runs from inside a Claude session.

### Phase 4: user-level Claude home
- **Pre:** phases 2 and 3.
- **Steps:** symlink `~/.claude/CLAUDE.md` → `$WS/claude-home/CLAUDE.md` and `~/.claude/skills/handoff` → `$WS/claude-home/skills/handoff`. For `~/.claude/settings.json`: if none exists, symlink it → `$WS/claude-home/settings.json`; if one exists, read it, back it up, MERGE its keys (permissions, env, hooks, plugins) into `$WS/claude-home/settings.json` with the human's agreement, then symlink. Never replace a file you haven't read. Edit the targets in place from then on (never `mv`, `cp` or `sed -i` onto a symlink: that silently forks the live copy). **Second plan account:** repeat these symlinks under that account's `CLAUDE_CONFIG_DIR` and run `CLAUDE_CONFIG_DIR=<dir> claude mcp add --scope user grayboard -- <binary> mcp` there; MCP registrations are per config dir.
- **Check:** `readlink ~/.claude/settings.json` prints the repo path; `python3 -c 'import json,sys; json.load(open(sys.argv[1]))' ~/.claude/settings.json` exits 0; `claude plugin test $WS/claude-home/mods/context-watch` and `…/fresh-start` pass; `claude mcp list` shows grayboard.

### Phase 4b: tmux
- **Pre:** phase 1. Before phase 6, so lane panes open with it.
- **Steps:** `mkdir -p ~/.tmux`, then symlink `~/.tmux.conf` → `$WS/dotfiles/tmux.conf` and `~/.tmux/grid.sh` → `$WS/dotfiles/tmux/grid.sh`. If a `~/.tmux.conf` (or `~/.config/tmux/tmux.conf`) exists, read it, back it up and merge its settings into `$WS/dotfiles/tmux.conf` with the human's agreement first. Tell the human that the prefix becomes Ctrl+Space (Ctrl+b is Claude Code's background key) and show them the bindings in section 2. On Linux with a tmux built with systemd support, also symlink `~/.config/systemd/user/tmux-spawn-.scope.d/50-memory.conf` → `$WS/dotfiles/systemd/tmux-spawn-.scope.d/50-memory.conf` (create the directory) and run `systemctl --user daemon-reload`; only panes opened afterwards get the cap. Load the config in a running server with `tmux source-file ~/.tmux.conf`.
- **Check:** `tmux -L setup-check -f ~/.tmux.conf new-session -d -x 240 -y 60 && tmux -L setup-check show -gv prefix && tmux -L setup-check kill-server` prints `C-Space` and no config error. In the human's own tmux, Prefix `G` opens a window of 6 panes, 3 wide by 2 tall. If the memory cap is installed, in a new pane `systemctl --user show "$(basename "$(cut -d: -f3 /proc/self/cgroup)")" -p MemoryMax -p OOMPolicy` prints a byte count near 40% of RAM and `OOMPolicy=continue`; `MemoryMax=infinity` means this tmux doesn't make per-pane scopes, so the cap does nothing.

### Phase 5: guards and hooks
- **Pre:** phase 4.
- **Steps:** edit `hooks/guard-rules.tsv` for this human's dangerous shapes (prod contexts, the prod branch, secrets paths): fill or delete each example row, rewrite each kept row's reason to fit this setup, and delete the "Replace these examples" comment. Keep rows few and aimed at plausible accidents (invariant 9).
- **Check:** pipe a PreToolUse JSON for a command a row should catch into `hooks/guard.sh` and see the decision on stdout plus a new line in the bounce log; pipe a harmless command and see no output. With the shipped `--no-verify` deny row: `printf '%s' '{"tool_name":"Bash","tool_input":{"command":"git commit --no-verify -m x"},"cwd":"'$WS'"}' | GUARD_LOG_DIR=<scratch dir> WORKSPACE_ROOT=$WS $WS/hooks/guard.sh` prints a `deny` and writes `<scratch dir>/<date>.jsonl`; the same with `git status` prints nothing.

### Phase 6: lanes and the PM
- **Pre:** phases 2, 3, 4, 5.
- **Steps:** write `$WS/.lane.conf` from the example (aliases, PM handle). For must-ask 2, draft each product repo's `CLAUDE.md` from `templates/repo-CLAUDE.md` in a lane worktree of that repo (`$WS/bin/lane up claude-md <repo> --no-launch`, commit on its `worktree-claude-md` branch), never in the anchor checkout (an anchor with local changes stops `lane up` fast-forwarding it); show the human the diff and merge only on their yes. The human starts the PM in tmux: `cd $WS && env BUS_IDENTITY=<pm-handle> claude --dangerously-load-development-channels server:grayboard` (the flag lets bus pushes arrive mid-session). Start a lane: `$WS/bin/lane up <name> <repo>`. Set up the PM's digest jobs from `.claude/pm-digest.md`, listing existing jobs first. Show the human the allow rules in `$WS/.claude/settings.json` (`bin/pm-answer`, `bin/dialogwatch`, `bin/idlewatch`, run by absolute path): they let the PM answer lane dialogs without a prompt of its own, which widens what it may do, so keep them only on the human's yes. Without them every answer raises a dialog in the PM's pane. Then the PM arms the watchers per its directive D-0020 (`pgrep` first, one Monitor each, re-armed on expiry), and answers or routes dialogs per D-0019.
- **Check:** `$WS/bin/lane up smoke <repo> --no-launch` creates `$WS/.lanes/<repo>/smoke` on branch `worktree-smoke`, seeds `.claude/HANDOFF.md` from the template, and prints a launch command containing `BUS_IDENTITY=`; `git -C $WS/<repo> worktree list` shows it. Run `python3 $WS/checks/bus-dm-check.py <pm-handle> <lane-handle> --grayboard <binary>` with the real handles, and have the human watch one real DM from the lane arrive in the PM pane. Clean up: `git -C $WS/<repo> worktree remove $WS/.lanes/<repo>/smoke` and `git -C $WS/<repo> branch -D worktree-smoke`.
- **Check (watchers):** with at least one lane running, `$WS/bin/idlewatch --once` prints one line per lane (`busy`, `idle`, `nodone` or `dialog`) that matches what its pane shows, and `$WS/bin/dialogwatch --once` prints `DIALOG <lane> <pane>` for each lane showing a permission dialog and nothing else. `$WS/bin/pm-answer <an idle lane's pane> 1 x 'check'` exits 1 with "no permission dialog showing" and sends no key. Then the first time a lane shows a dialog the PM may answer, it answers through `pm-answer` and `.claude/pm-answer.log` ends with `result: answered Yes` (or `No`). If a pane's state and its `--once` line disagree, the screen wording has changed: fix the patterns before relying on the watchers.

### Upgrading a workspace built from an earlier version
Already running a workspace from an earlier blueprint? Pick up the lane watch and dialog tools without a rebuild. Run these from the PM pane or a shell on the host; `$WS` is the workspace root.
1. Copy `templates/bin/dialogwatch`, `idlewatch` and `pm-answer` to `$WS/bin/` and `chmod +x` them. Nothing in them needs filling in.
2. Add `HUMAN_NAME=<the human's name>` to `$WS/.lane.conf` (see `templates/.lane.conf.example`); `PM_HANDLE` is already there.
3. Merge the five `permissions.allow` entries from `templates/.claude/settings.json` into `$WS/.claude/settings.json`, with `__WORKSPACE_ROOT__` replaced by `$WS`. Read the file first, merge, never replace it, and keep them only on the human's yes (phase 6).
4. Add the three directives with your own bundle's CLI, never by copying the template files (your ids differ): run `$WS/bin/knowledge add directive …` once each with the title, description, rule, why, apply-when, trigger, scope and tags from `templates/knowledge/directives/D-0018-*`, `D-0019-*` and `D-0020-*`, with `--source terminal:<today>`. Then add the CLAUDE.md line from `templates/CLAUDE.md` (the `[D-0018]` line, with your new id and filled names), and run `index`, `lint` and `knowledge commit`.
5. Restart the PM (or `/clear` it) so it loads the new rules and settings, and have it arm the watchers.
6. Run the phase 6 watcher check. Lanes launched by the earlier `bin/lane` are already tagged `@lane` and `@lane_ws`, so running lanes are seen without a relaunch.

**tmux config (added 2026-12-08).** Copy `templates/dotfiles/` to `$WS/dotfiles/`, add `!/dotfiles/` to `$WS/.gitignore` after `!/claude-home/`, then follow phase 4b. Running lanes keep working; each window re-grids the next time a pane opens or closes in it.

### Phase 7: operate
- Measure a baseline before tuning anything: first-turn context tokens, re-reads after resume, repeated corrections per 100 human messages. Plan usage per account comes from `/usage` (the digest reads it).
- Knowledge triggers start in `hook_mode: log`. Schedule a readout (hits in `.claude/knowledge-hits.log`, false-positive rate); switch `config.json` to `enforce` only after it (see 6.14).
- `__WRAP_TOKENS__` is text in CLAUDE.md; the context-watch reminder bands are hardcoded in `claude-home/mods/context-watch/hooks/register.ts` (180K/200K/230K). Change both together if the wrap point moves.

---

## 4. Parameters and must-ask questions

| Parameter | Placeholder | File(s) | Example | Notes |
|---|---|---|---|---|
| Workspace root | `__WORKSPACE_ROOT__` | `CLAUDE.md`, `claude-home/settings.json`, `.claude/settings.json` | `/home/sam/acme` | Absolute; hooks run by literal path. |
| Org name | `__ORG__` | `CLAUDE.md` | Acme | Title only. |
| Human's name | `__HUMAN__` | `CLAUDE.md`, `claude-home/CLAUDE.md`, `.claude/pm-digest.md`, `.lane.conf.example` | Sam | `HUMAN_NAME` in `.lane.conf` names them in the PM's decline feedback; keep it equal to the CLAUDE.md line [D-0018]. |
| Human's bus handle | `__HUMAN_HANDLE__` | `knowledge/` (config.json, indexes, directives), `.claude/pm-digest.md` | `sam` | Lowercase; the `from=` on their bus messages. |
| Setup date | `__SETUP_DATE__` | `knowledge/directives/*.md` | `2026-01-15` | The starter directives' source date. |
| PM bus handle | `__PM_HANDLE__` | `CLAUDE.md` | `pm` | Also `PM_HANDLE` in `.lane.conf`. |
| Product repos and aliases | (none) | `.lane.conf` `ALIAS_*`, `BASE_*` | `ALIAS_be=backend` | Base ref per repo. |
| Default model | `__DEFAULT_MODEL__` | `claude-home/settings.json` | the current Opus id | Look up current ids live: `curl -s https://api.anthropic.com/v1/models -H "x-api-key: $ANTHROPIC_API_KEY" -H 'anthropic-version: 2023-06-01'`, or without an API key the id `claude` shows in `/model`; don't use one from memory. |
| Model policy | `__MODEL_POLICY__` | `claude-home/CLAUDE.md` | top model for design only; Opus for mechanical work | Section 6.8. |
| Wrap point | `__WRAP_TOKENS__` | `CLAUDE.md`, `claude-home/CLAUDE.md` | 200K | Invariant 6; reminder bands are in context-watch `register.ts` (phase 7). |
| Grayboard binary | `__GRAYBOARD_BIN__` | `claude-home/settings.json` | `/home/sam/.local/bin/grayboard` | Absolute; version looked up live (phase 3). |
| Prod boundary | `__PROD_KUBE_CONTEXT__`, `__PROD_BRANCH__` | `hooks/guard-rules.tsv` | `prod-eks`, `main` | Must-ask 3; delete rows that don't apply. |
| Shell | `__SHELL__` | `claude-home/CLAUDE.md` | zsh | Affects quoting guidance. |
| Human background | `__BACKGROUND__` | `claude-home/CLAUDE.md` | "20 years backend Java; new to K8s" | Drives explanation style. |
| Tracker | `__TRACKER__` | `.claude/pm-digest.md` | Jira project ENG | For the PM digest. |
| Digest times | `__DIGEST_TIMES__` | `.claude/pm-digest.md` | 08:00, 18:00 local | |
| Accounts | (none) | `lane up --config-dir` | `~/.claude-acct2` | Only if the human has more than one plan account (phase 4). |

**Must-ask (ask the human; don't infer):**
1. Where is the workspace root, and which product repos (with remotes) go in it?
2. What may lanes push, and which branches deploy where, per repo? (Goes in each repo's own CLAUDE.md, proposed to the human as a commit in that repo; phase 6.)
3. What is prod, and how does a change reach it? Which commands touch it? (Drives guard rows and tier 3.)
4. What is the spend policy: any standing grant the PM may use, with a cap?
5. Which model drives design work, and which does mechanical work? How many plan accounts?
6. How does the human want to be reached for decisions (bus DM handle, Slack, both), when are digests useful, and which tracker holds the work (`__TRACKER__`; with none, delete digest step 3 and renumber the rest)?
7. Background and preferences for the user CLAUDE.md: what they know deeply, what they're new to, shell.
8. Does the workspace run on a cloud host? If yes (phase H), also ask:
   1. Which AWS account (a dedicated one, or an existing one the human administers), and does the human have admin credentials for it on their machine?
   2. Which region? (Near the human; check the instance type is offered there.)
   3. Network: attach to an existing subnet (which one, and does it have a NAT route?) or create a VPC; if created, public IPv4 with no ingress (cheaper) or private behind NAT (no public address; ~$33/month more)? Does org policy forbid public addresses?
   4. Lane read policy: which AWS reads do lanes need (logs, cluster metadata, container registry pulls, their own test secrets)? Metadata-wide `ViewOnlyAccess`, yes or no? Any grants outside IAM (a cluster access entry, a database user)? What must lanes never touch?
   5. Size and hours: how many lanes at once, roughly how many hours a day, amd64 or arm64; the monthly estimate goes back to the human before apply.
   6. Who operates the box (which IAM users or roles get `operator_policy_json`), and do they want SSH (keys) or Session Manager shells only?
   7. Where do the Terraform root and its state live (`$WS/infra/devbox` with local state for one operator, an S3 backend with `use_lockfile` for more), and who runs applies?
   8. Idle stop threshold (default 2 h), the evening wind-down time, snapshot retention (default 7 days), and an SNS topic or email for the silent-publisher alarm.

---

## 5. Adapt vs keep

| Keep as-is (method) | Adapt (values) |
|---|---|
| Invariants 1–13 | Paths, handles, repo aliases, account dirs |
| Knowledge record types, CLI-only writes, mandatory sources, never-delete, budgeted ACTIVE files | Scope names, budget size, human handle in `config.json` |
| Lane layout outside repos; anchors read-only; PM alone at root | Which repos exist; base branches |
| Handoff CURRENT format and ≤ ~6K cap; wrap band 180–220K | Exact wrap number if the model's window differs; re-measure |
| Routing through the PM; standalone decision asks (context, options, tradeoffs, recommendation) | Channel the human reads (bus, Slack) |
| Proportional process; tiered approvals (dev/reversible none, prod-via-CI PM, irreversible/IAM/spend human) | What counts as prod, the release checklist items |
| Guards for honest accidents; bounce log; FP fix tickets to the guard owner | Guard rows themselves |
| Filing bar: a ticket names who gets hurt, the failure and likelihood | Tracker, buckets, priority labels, work order |
| No-spend-without-estimate; turn off automatic spend paths first | Caps, grants, thresholds |
| Measure before optimizing; trials get a scheduled readout | Which metrics |
| Host: no ingress, Session Manager only; instance role → lane role; IMDS hop 1; idle stop on sessions and CPU together; wind-down then stop | Account, region, network, instance size, lane read policy, idle threshold |

Don't import the reference workspace's product rules (its domain, customers, buckets, North Star, people) as method. They are rulings for one company.

---

## 6. Anti-patterns, each tied to its incident

1. **Paraphrase hardening into the human's rule.** A summary became "$0 cloud" and was cited as policy; a second assistant posting through the human's account was taken as the human's go; an agent-written ban was later found "never the human's wording". *Instead:* invariant 3; decision records quote verbatim with a source id.
2. **Wrapping early to save re-read cost.** Proposed three times; measured 1.35x cost per unit of work at 150K vs 200K. *Instead:* invariant 6.
3. **Layered handoffs.** Stale lines in a growing log misled resumes; rules piled up in handoffs. *Instead:* invariant 5.
4. **Guards hardened against crafted tricks.** ~120K tokens per exotic-bypass round; a third of the platform backlog was agents guarding agents. *Instead:* invariant 9.
5. **Ceremony on reversible steps.** Multi-pass release packets with no customers in prod. *Instead:* invariant 8; a reversible release with a tested rollback is approved on its checklist alone.
6. **Building protection for the agents' own process.** A lane asked the human for a break-glass session to protect internal logs nobody threatened. *Instead:* audit and provenance go into the product; agent-process records only after a real incident.
7. **"File every finding."** 1,164 tickets created vs 613 closed in three weeks; open count 505 → 669 in 3 days. *Instead:* a ticket names who gets hurt, the concrete failure and its likelihood; anything else is one line on the current ticket.
8. **Expensive model everywhere.** Advisor-style review calls re-read ~150K tokens at top-model prices (~$1.90 each); 109 calls in ~10 h were a third of all spend. Close audits on the top model cost 2.3x for no more blockers found; a 33-finding side-by-side matched on every verdict at 2.0x the cost. *Instead:* top model for design drafting and open research only; Opus for audits, verification and mechanical work; pass the subagent model explicitly.
9. **Polling and pushing to iterate.** Wait loops and CI-status polls burned measurable tokens; CI overage ran ~2,120 runner-minutes a day. *Instead:* background commands, notifications and monitors with deadlines; iterate locally and read live state.
10. **Shell-quoted prose and variable-path scripts.** A heredoc handoff write broke under zsh and fell back to a human prompt; `bash $VAR/x.sh` loops stalled the PM pane. *Instead:* write prose with the Write tool and splice with a small script run by literal absolute path, one per call.
11. **Interactive prompts through `!`.** `read -rsp` got EOF under a no-TTY bang command and blanked an API token mid-release. *Instead:* have the human put the literal value in the command or edit the file in their own shell; back up first, verify after.
12. **Subagents hanging on guard prompts.** A subagent's prompt queues in the parent's pane, which nobody watches: two review rounds (12 agents, 2+ hours) died that way. *Instead:* every reviewer brief carries an inline command-hygiene block (scripts written with Write and run by absolute path, no `cd`, no `$var` paths, no heredoc interpreters, no `bash -c` probes); check for transcripts idle over 10 minutes on a tool call.
13. **Re-creating scheduled jobs on every resume.** Eight digest crons piled up; a duplicate digest fired 30 minutes after the real one. Monitors armed twice fire twice; un-re-armed ones die silently. *Instead:* list existing jobs and running monitor scripts before arming.
14. **Hard hooks for nuanced rules.** A hook that denied `fresh_start` in any reply turn was added and removed the same day. Regex trigger hooks on rules fired false positives about half the time (agents quoting their own rules) and didn't reduce repeats. *Instead:* hard hooks only for mechanical facts (stall-on-intent, DMs to the human); trial rule triggers in log-only mode with a scheduled readout.
15. **`claude --resume <name>` from scripts.** Opens an interactive picker and hangs the pane; two lanes stuck in a day. *Instead:* relaunch plain; state is in the handoff.
16. **Nested in-repo worktrees.** See invariant 4.
17. **Unlabelled PM declines.** A lane sat parked 2 hours believing a PM decline was the human's. *Instead:* PM declines start with a fixed prefix naming the PM.
18. **Pointing the human at a terminal or a bare id.** The terminal was wiped by the next `/clear`; the human can't see bus message ids. *Instead:* every decision ask stands alone (context, options, tradeoffs, recommendation); name threads by topic and date.
19. **Burying alerts in digests.** An account-recovery alert sat as the last digest line under "no open decisions". *Instead:* a possible security event gets its own immediate message.
20. **Human-speed estimates.** A 3–4 day estimate landed in under an hour. *Instead:* price steps from measured loop times; separate machine, lane and human time.
21. **Priority without an owner.** A top-priority cost fix sat on a local branch across a wrap, mislabelled "parked", and cost "hundreds of dollars". *Instead:* every priority item keeps a named owning lane with a claim until its effect is measured; the PM re-dispatches unowned items each digest.
22. **Uncapped LLM spend paths.** $153 in two days of evals; an org allowance used up in ~2 days; a daily LLM cron nobody read. *Instead:* invariant 11.
23. **Unscheduled trials.** A tooling trial's readout was never delivered; a later check found zero uses. *Instead:* every trial names its metric and readout date up front.
24. **Idle stop on CPU alone.** It stopped the host under an attached, working human (an idle shell and an empty box both sit near 1% CPU), and its window still held the previous run's idle datapoints after a quick restart. *Instead:* the box publishes idle only after no session, no busy CPU and enough uptime, all for the whole window; CloudWatch does the stop.
25. **Unwatched dialogs and drifting screen patterns.** Lanes sat for hours on permission dialogs nobody saw, and one sat on a dialog after a Claude Code release swapped the order of its footer hints: the watcher still ran but stopped matching, and the idle watcher reported the dialog as an idle lane. *Instead:* the PM arms `dialogwatch` and `idlewatch` at each resume and re-arms them on expiry; after an upgrade it checks `idlewatch --once` against the panes; and a pattern that lists one wording accepts its known variants.
