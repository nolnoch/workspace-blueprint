"""Transcript extract, recall and the trigger check behind the hooks (Stop block, dm_send deny, prompt nudge).

Run: uv run --no-project python -m unittest discover -s bin/tests/knowledge -v
The bundle copy sits in a temp workspace, so the CLI's cwd-to-scope mapping (workspace = the bundle's parent) applies.
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from test_knowledge import CLI, FIXTURE, base_env


def record(kind: str, content, ts: str = "2026-11-02T10:00:00.000Z", **extra) -> dict:
    return {"type": kind, "timestamp": ts, "message": {"role": kind, "content": content}, **extra}


def jsonl(*recs: dict) -> str:
    return "".join(json.dumps(r) + "\n" for r in recs)


class Case(unittest.TestCase):
    def setUp(self):
        self.ws = Path(tempfile.mkdtemp(prefix="knowledge-p3-"))
        self.root = self.ws / "knowledge"
        shutil.copytree(FIXTURE, self.root)
        self.hits = self.ws / "hits.log"
        self.projects = self.ws / "projects"
        self.k("index")

    def tearDown(self):
        shutil.rmtree(self.ws)

    def env(self, **extra: str) -> dict:
        return base_env(KNOWLEDGE_HITS_LOG=str(self.hits), KNOWLEDGE_ROOT=str(self.root), **extra)

    def k(self, *argv: str, check: bool = True, stdin: str | None = None, **env: str) -> subprocess.CompletedProcess:
        p = subprocess.run([sys.executable, str(CLI), *argv], capture_output=True, text=True, input=stdin,
                           env=self.env(**env))
        if check and p.returncode != 0:
            raise AssertionError(f"knowledge {' '.join(argv)} exited {p.returncode}\n{p.stdout}\n{p.stderr}")
        return p

    def project(self, name: str = "proj") -> Path:
        d = self.projects / name
        d.mkdir(parents=True, exist_ok=True)
        return d

    def extract(self, *extra: str) -> str:
        return self.k("extract", "--projects-dir", str(self.projects), "--project", "proj", *extra).stdout

    def recall_lines(self, session: str) -> list[list[str]]:
        text = (self.root / ".recall" / f"{session}.txt").read_text()
        return [ln.split("\t") for ln in text.splitlines()]


class Extract(Case):
    def test_keeps_human_assistant_and_bus_text_only(self):
        (self.project() / "s1.jsonl").write_text(jsonl(
            record("user", "alex says: wrap at 200K"),
            record("user", [{"type": "tool_result", "content": "secret tool output"}]),
            record("assistant", [{"type": "thinking", "thinking": "hidden"},
                                 {"type": "text", "text": "Line one\nline\ttwo"},
                                 {"type": "tool_use", "name": "Bash", "input": {"command": "ls"}}]),
            record("user", '<channel source="grayboard" message_id="7" from="alex" human="true">go</channel>',
                   isMeta=True),
            record("user", "<system-reminder>injected</system-reminder>", isMeta=True),
            record("user", "kept <system-reminder>dropped</system-reminder> text"),
            record("user", "<task-notification>agent done</task-notification>"),
            record("user", "<command-name>/clear</command-name>"),
            record("assistant", [{"type": "text", "text": "subagent text"}], isSidechain=True),
            record("user", "summary of earlier", isCompactSummary=True),
            {"type": "attachment", "timestamp": "2026-11-02T10:00:00Z"},
        ) + '{"type": "user", "message": {"content": "torn la')  # partial last line: not read yet
        out = self.extract()
        self.assertIn("1 transcript(s) read, 4 new line(s)", out)
        rows = self.recall_lines("s1")
        self.assertEqual([r[2] for r in rows], ["user", "assistant", "channel", "user"])
        self.assertEqual(rows[0], ["s1", "2026-11-02T10:00:00Z", "user", "alex says: wrap at 200K"])
        self.assertEqual(rows[1][3], "Line one ⏎ line two")
        self.assertIn('human="true">go</channel>', rows[2][3])
        self.assertEqual(rows[3][3], "kept  text")
        blob = (self.root / ".recall" / "s1.txt").read_text()
        for gone in ("secret tool output", "hidden", "injected", "agent done", "/clear", "subagent", "summary of"):
            self.assertNotIn(gone, blob)

    def test_mid_turn_messages_extract_under_their_senders_role(self):
        def queued(kind: str, prompt: str) -> dict:
            return {"type": "attachment", "timestamp": "2026-11-02T10:00:00.000Z",
                    "attachment": {"type": "queued_command", "prompt": prompt, "origin": {"kind": kind}}}
        bus = '<channel source="grayboard" message_id="9" from="alex" human="true">mid-turn ruling</channel>'
        (self.project() / "s4.jsonl").write_text(jsonl(
            queued("channel", bus),
            {"type": "queue-operation", "operation": "remove", "content": bus, "timestamp": "2026-11-02T10:00:01Z"},
            queued("human", "typed while you were working"),
            queued("human", "<command-name>/clear</command-name>"),
            queued("task-notification", "<task-notification>agent done</task-notification>"),
            queued("peer", '<agent-message from="a1">subagent report</agent-message>'),
            {"type": "attachment", "attachment": {"type": "other", "prompt": "unrelated", "origin": {"kind": "human"}}},
            record("user", 'Another Claude session sent a message:\n<teammate-message teammate_id="a">report'),
        ))
        self.extract()
        rows = self.recall_lines("s4")
        self.assertEqual([(r[2], r[3]) for r in rows], [("channel", bus), ("user", "typed while you were working")])

    def test_a_malformed_origin_does_not_stop_extract(self):
        (self.project() / "s6.jsonl").write_text(jsonl(
            {"type": "attachment", "attachment": {"type": "other", "origin": "a string"}},
            {"type": "attachment", "attachment": {"type": "queued_command", "prompt": "x", "origin": "a string"}},
            record("user", "still read"),
        ))
        self.extract()
        self.assertEqual([r[3] for r in self.recall_lines("s6")], ["still read"])

    def test_a_fresh_config_dir_without_projects_extracts_nothing(self):
        missing = str(self.projects)  # not created until a test writes a transcript
        self.assertEqual(self.k("extract", "--projects-dir", missing, "--quiet").returncode, 0)
        self.assertNotEqual(self.k("extract", "--projects-dir", missing, "--project", "x", check=False).returncode, 0)

    def test_removing_the_manifest_rebuilds_live_extracts_and_keeps_aged_out_ones(self):
        src = self.project() / "live.jsonl"
        src.write_text(jsonl(record("user", "live text")))
        aged = self.project() / "aged.jsonl"
        aged.write_text(jsonl(record("user", "only copy")))
        self.extract()
        aged.unlink()
        live_txt = self.root / ".recall" / "live.txt"
        live_txt.write_text("live\t?\tuser\trow from an older extractor\n")
        (self.root / ".recall" / "manifest.json").unlink()
        self.extract()
        self.assertEqual([r[3] for r in self.recall_lines("live")], ["live text"])
        self.assertEqual([r[3] for r in self.recall_lines("aged")], ["only copy"])

    def test_a_failed_first_extract_still_tells_recall_to_run_extract(self):
        self.assertEqual(self.k("extract", "--projects-dir", str(self.projects), "--project", "nope",
                                check=False).returncode, 2)
        self.assertTrue((self.root / ".recall" / ".lock").exists())
        out = self.k("recall", "anything", "--kind", "transcript", check=False).stdout
        self.assertIn("run `knowledge extract`", out)
        self.assertNotIn("no line holds every term", out)

    def test_default_scope_is_the_workspace_and_what_sits_under_it(self):
        key = re.sub(r"[^A-Za-z0-9]", "-", str(self.root.resolve().parent))
        for name, session in ((key, "own"), (key + "--lanes-repo-lane", "lane"), (key + "x", "sibling"), ("-tmp-rehearsal", "tmp")):
            (self.project(name) / f"{session}.jsonl").write_text(jsonl(record("user", f"from {session}")))
        self.k("extract", "--projects-dir", str(self.projects))
        found = sorted(p.stem for p in (self.root / ".recall").glob("*.txt"))
        self.assertEqual(found, ["lane", "own"])

    def test_default_projects_dir_follows_claude_config_dir(self):
        config_dir = self.ws / "claude-config"
        key = re.sub(r"[^A-Za-z0-9]", "-", str(self.root.resolve().parent))
        d = config_dir / "projects" / key
        d.mkdir(parents=True)
        (d / "cfg.jsonl").write_text(jsonl(record("user", "via config dir")))
        self.k("extract", CLAUDE_CONFIG_DIR=str(config_dir))
        self.assertEqual([r[3] for r in self.recall_lines("cfg")], ["via config dir"])

    def test_concurrent_runs_do_not_duplicate_rows(self):
        src = self.project() / "s5.jsonl"
        src.write_text(jsonl(*(record("user", f"line {i}") for i in range(2000))))
        self.extract()  # only an append can duplicate: a run from offset 0 truncates what it writes
        with src.open("a") as f:
            f.write(jsonl(*(record("user", f"line {i}") for i in range(2000, 4000))))
        cmd = [sys.executable, str(CLI), "extract", "--projects-dir", str(self.projects), "--project", "proj", "--quiet"]
        procs = [subprocess.Popen(cmd, env=self.env()) for _ in range(6)]
        self.assertEqual([p.wait(timeout=60) for p in procs], [0] * 6)
        self.assertEqual(len(self.recall_lines("s5")), 4000)

    def test_incremental_appends_only_new_lines_and_rebuilds_a_replaced_file(self):
        src = self.project() / "s2.jsonl"
        src.write_text(jsonl(record("user", "first")))
        self.extract()
        self.assertIn("0 transcript(s) read", self.extract())  # unchanged file is skipped
        with src.open("a") as f:
            f.write(jsonl(record("assistant", [{"type": "text", "text": "second"}])))
        self.assertIn("1 transcript(s) read, 1 new line(s)", self.extract())
        self.assertEqual([r[3] for r in self.recall_lines("s2")], ["first", "second"])
        manifest = json.loads((self.root / ".recall" / "manifest.json").read_text())
        self.assertEqual(manifest["files"][str(src)]["offset"], src.stat().st_size)
        src.write_text(jsonl(record("user", "rewritten")))  # shorter than the stored offset: rebuild
        self.extract()
        self.assertEqual([r[3] for r in self.recall_lines("s2")], ["rewritten"])

    def test_recall_dir_ignores_itself(self):
        (self.project() / "s7.jsonl").write_text(jsonl(record("user", "x")))
        self.extract()
        self.assertEqual((self.root / ".recall" / ".gitignore").read_text(), "*\n")
        self.k("lint")  # the extracts don't disturb lint


class Recall(Case):
    def setUp(self):
        super().setUp()
        (self.project() / "s3.jsonl").write_text(jsonl(
            record("user", "old: lower the wrap point please", ts="2026-10-20T09:00:00Z"),
            record("assistant", [{"type": "text", "text": "new: the wrap point stays at 200K"}],
                   ts="2026-11-01T09:00:00Z"),
            record("user", "new: the wrap point stays at 200K", ts="2026-11-01T09:05:00Z"),  # duplicate text
            record("user", "unrelated words", ts="2026-11-01T09:06:00Z"),
        ))
        self.extract()

    def test_records_rank_first_deprecated_last_then_transcripts_newest_first(self):
        out = self.k("recall", "dispatch").stdout
        rec = out.split("## Transcripts")[0]
        self.assertLess(rec.index("D-0003 [directive]"), rec.index("D-0002 [directive] [DEPRECATED"))
        self.assertIn("superseded by D-0003", rec)
        self.assertRegex(rec, r"D-0003 \[directive\] dispatch CI .* — directives/D-0003-dispatch-spend\.md:\d+")
        out = self.k("recall", "wrap point").stdout
        tr = out.split("## Transcripts")[1]
        self.assertLess(tr.index("2026-11-01T09:00"), tr.index("2026-10-20T09:00"))
        self.assertEqual(tr.count("stays at 200K"), 1)  # the repeated text shows once
        self.assertRegex(tr, r"s3@2026-11-01T09:00 assistant: .* — \.recall/s3\.txt:2")

    def test_kind_since_role_and_no_match(self):
        out = self.k("recall", "wrap point", "--kind", "transcript", "--since", "2026-10-25").stdout
        self.assertNotIn("## Records", out)
        self.assertNotIn("lower the wrap", out)
        out = self.k("recall", "wrap point", "--kind", "transcript", "--role", "user").stdout
        self.assertNotIn("assistant:", out)
        p = self.k("recall", "zzzunfound", check=False)
        self.assertEqual(p.returncode, 1)

    def test_output_is_capped_near_3k_tokens(self):
        long = " ".join(["capword filler"] * 200)
        (self.project() / "s4.jsonl").write_text(jsonl(*(
            record("user", f"{i} {long}", ts=f"2026-11-01T10:{i % 60:02d}:00Z") for i in range(300))))
        self.extract()
        out = self.k("recall", "capword", "--kind", "transcript", "--limit", "300").stdout
        self.assertLessEqual(len(out), 3000 * 4 + 200)
        self.assertIn("cut at the 3000-token cap", out)


class Triggers(Case):
    def hook(self, mode: str, event: dict) -> subprocess.CompletedProcess:
        return self.k("check", "--hook", mode, stdin=json.dumps(event))

    def test_triggers_tsv_is_generated_and_linted(self):
        tsv = (self.root / ".triggers.tsv").read_text()
        self.assertIn("D-0001\tall-lanes\twrap point\t\tKeep the lane wrap at 180-220K.", tsv)
        self.assertNotIn("D-0002", tsv)  # deprecated directives don't trigger
        (self.root / ".triggers.tsv").write_text(tsv + "D-0009\tpm\tx\t\ty\n")
        p = self.k("lint", check=False)
        self.assertIn(".triggers.tsv: differs from the generated index", p.stdout)

    def test_plain_match_and_negation(self):
        p = self.k("check", check=False, stdin="Proposal: let's lower the Wrap Point to 120K.")
        self.assertEqual(p.returncode, 1)
        self.assertTrue(p.stdout.startswith("D-0001\twrap point\t"))
        p = self.k("check", check=False, stdin="We will not move the wrap point.")
        self.assertEqual((p.returncode, p.stdout), (0, ""))

    def test_a_quoted_phrase_does_not_fire(self):
        for text in ('The hook fired on "lower the wrap point" again.', "It matched “wrap point”.",
                     "The trigger `wrap point` is noisy."):
            p = self.k("check", check=False, stdin=text)
            self.assertEqual((p.returncode, p.stdout), (0, ""), text)
        p = self.k("check", check=False, stdin='Lower the wrap point, as "agreed".')  # quote elsewhere on the line
        self.assertEqual(p.returncode, 1)

    def test_trigger_unless_exempts_its_paragraph_only(self):
        self.k("retrigger", "D-0001", "--unless", r"\bcan'?t be undone\b", "--reason", "irreversible-step exemption")
        self.assertIn("wrap point\t(?:\\bcan'?t be undone\\b)\t", (self.root / ".triggers.tsv").read_text())
        self.k("lint")
        p = self.k("check", check=False, stdin="Lower the wrap point for this run; it can't be undone.")
        self.assertEqual((p.returncode, p.stdout), (0, ""))
        p = self.k("check", check=False, stdin="That one can't be undone.\n\nLower the wrap point here.")
        self.assertEqual(p.returncode, 1)  # the exemption sits in another paragraph
        self.k("retrigger", "D-0001", "--drop-unless", r"\bcan'?t be undone\b", "--reason", "revert")
        self.assertIn("wrap point\t\t", (self.root / ".triggers.tsv").read_text())
        p = self.k("retrigger", "D-0001", "--drop-unless", "zzz", "--reason", "x", check=False)
        self.assertIn("has no trigger_unless", p.stderr)

    def test_a_negated_exemption_does_not_exempt(self):
        self.k("retrigger", "D-0001", "--unless", r"\biam\b", "--reason", "exempt case")
        p = self.k("check", check=False, stdin="Lower the wrap point? It is dev only, with no IAM.")
        self.assertEqual(p.returncode, 1)  # it lists the exemption as absent
        p = self.k("check", check=False, stdin="Lower the wrap point; the plan creates IAM roles.")
        self.assertEqual((p.returncode, p.stdout), (0, ""))

    def test_lint_compiles_trigger_unless_joined(self):
        self.k("retrigger", "D-0001", "--unless", "(?i)wrap", "--reason", "an inline global flag")
        p = self.k("lint", check=False)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn("doesn't compile joined", p.stdout + p.stderr)

    def test_dm_send_passes_on_an_exempt_or_quoted_hit(self):
        self.k("retrigger", "D-0003", "--unless", r"\biam\b", "--reason", "exempt case")
        ev = {"cwd": str(self.ws), "tool_name": "mcp__grayboard__dm_send"}
        for body in ("Should I dispatch it? The plan creates IAM roles.", 'You blocked "should I dispatch" again.'):
            self.assertEqual(self.hook("pretooluse", {**ev, "tool_input": {"to": "be", "body": body}}).stdout, "", body)
        self.assertFalse(self.hits.exists())

    def test_stop_blocks_with_id_and_rule_and_logs_the_hit(self):
        p = self.hook("stop", {"cwd": str(self.ws), "stop_hook_active": False,
                               "last_assistant_message": "Should I dispatch ABC-1 or let it bill?"})
        out = json.loads(p.stdout)
        self.assertEqual(out["decision"], "block")
        self.assertIn("D-0003: Dispatch.", out["reason"])
        log = self.hits.read_text().split("\t")
        self.assertEqual((log[1], log[2], log[3]), ("stop", str(self.ws), "D-0003"))

    def test_log_mode_records_the_hit_but_blocks_nothing(self):
        cfg = json.loads((self.root / "config.json").read_text())
        (self.root / "config.json").write_text(json.dumps({**cfg, "hook_mode": "log"}))
        text = "Should I dispatch ABC-1 or let it bill?"
        p = self.hook("stop", {"cwd": str(self.ws), "stop_hook_active": False, "last_assistant_message": text})
        self.assertEqual(p.stdout, "")
        p = self.hook("pretooluse", {"cwd": str(self.ws), "tool_name": "mcp__grayboard__dm_send",
                                     "tool_input": {"to": "be", "body": text}})
        self.assertEqual(p.stdout, "")
        self.assertEqual([l.split("\t")[1] for l in self.hits.read_text().splitlines()], ["stop", "pretooluse"])

    def test_hook_mode_rejects_other_values(self):
        cfg = json.loads((self.root / "config.json").read_text())
        (self.root / "config.json").write_text(json.dumps({**cfg, "hook_mode": "block"}))
        p = self.k("lint", check=False)
        self.assertIn("hook_mode must be", p.stderr)

    def test_stop_skips_when_stop_hook_active(self):
        p = self.hook("stop", {"cwd": str(self.ws), "stop_hook_active": True,
                               "last_assistant_message": "should I dispatch it?"})
        self.assertEqual(p.stdout, "")
        self.assertFalse(self.hits.exists())

    def test_hits_log_defaults_under_the_workspace(self):
        ev = {"cwd": str(self.ws), "stop_hook_active": False, "last_assistant_message": "should I dispatch it?"}
        p = subprocess.run([sys.executable, str(CLI), "check", "--hook", "stop"], input=json.dumps(ev),
                           capture_output=True, text=True, env=base_env(KNOWLEDGE_ROOT=str(self.root)))
        self.assertIn("block", p.stdout)
        self.assertIn("D-0003", (self.ws / ".claude" / "knowledge-hits.log").read_text())

    def test_scope_follows_the_session_directory(self):
        msg = {"stop_hook_active": False, "last_assistant_message": "should I dispatch it?"}
        repo = self.ws / "backend"
        repo.mkdir()
        self.assertEqual(self.hook("stop", {**msg, "cwd": str(repo)}).stdout, "")  # pm scope: PM lane only
        self.assertEqual(self.hook("stop", {**msg, "cwd": "/somewhere/else"}).stdout, "")
        p = self.hook("stop", {**msg, "cwd": str(repo), "last_assistant_message": "lower the wrap point"})
        self.assertIn("D-0001", p.stdout)  # all-lanes applies in a repo too

    def test_dm_send_is_denied_on_a_hit_and_other_tools_pass(self):
        ev = {"cwd": str(self.ws), "tool_name": "mcp__grayboard__dm_send",
              "tool_input": {"to": "alex", "body": "Should I dispatch the CI spend ticket?"}}
        out = json.loads(self.hook("pretooluse", ev).stdout)["hookSpecificOutput"]
        self.assertEqual((out["hookEventName"], out["permissionDecision"]), ("PreToolUse", "deny"))
        self.assertIn("D-0003", out["permissionDecisionReason"])
        self.assertEqual(self.hook("pretooluse", {**ev, "tool_input": {"to": "alex", "body": "done"}}).stdout, "")
        self.assertEqual(self.hook("pretooluse", {**ev, "tool_name": "Bash"}).stdout, "")

    def test_prompt_nudge_on_a_repeated_correction_cue(self):
        p = self.hook("prompt", {"cwd": str(self.ws), "prompt": "This is the third time you've raised that."})
        self.assertIn("knowledge recall", p.stdout)
        self.assertEqual(self.hook("prompt", {"cwd": str(self.ws), "prompt": "try again please"}).stdout, "")

    def test_retrigger_tightens_and_logs(self):
        self.k("retrigger", "D-0001", "--drop", "wrap point", "--add", "lower the wrap point", "--reason", "fp")
        self.assertIn("lower the wrap point", (self.root / ".triggers.tsv").read_text())
        self.assertIn("retrigger D-0001 by lane:test", (self.root / "log.md").read_text())
        p = self.k("retrigger", "D-0001", "--drop", "wrap at 1[0-5]0", "--drop", "lower the wrap point",
                   "--reason", "x", check=False)
        self.assertIn("no trigger left", p.stderr)
        self.k("lint")


if __name__ == "__main__":
    unittest.main()
