#!/usr/bin/env python3
"""Bus check: two grayboard MCP servers (the PM and one lane) exchange a direct message.

Usage: bus-dm-check.py PM_HANDLE LANE_HANDLE [--grayboard PATH] [--timeout SECONDS]

Starts `grayboard mcp` twice over stdio, once per handle (BUS_IDENTITY), and drives them as an MCP client would:
the PM sends a DM, the lane reads its inbox and replies in the thread, and the PM reads the reply. Exits 0 when the
round trip lands, 1 with the step that failed otherwise. Needs no Claude session and spends nothing. Every wait has
a deadline (--timeout, default 20 s per step).
"""
import argparse
import json
import os
import queue
import shutil
import subprocess
import sys
import threading
import time


class McpClient:
    def __init__(self, grayboard: str, handle: str, timeout: float):
        # Session-free env: a grayboard mcp that inherits a Claude Code session's variables (CLAUDECODE, its session
        # id, BUS_*) takes itself for that session's child and never binds the name. Keep the bus's own settings.
        keep = {"BUS_DB_PATH", "BUS_SOCK_DIR", "BUS_RETENTION_DAYS"}
        env = {k: v for k, v in os.environ.items()
               if not (k.startswith("CLAUDE") or (k.startswith("BUS_") and k not in keep))}
        env.update(BUS_IDENTITY=handle, BUS_LAUNCHER="1")
        self.handle, self.timeout, self.next_id = handle, timeout, 1
        self.proc = subprocess.Popen([grayboard, "mcp"], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                     stderr=subprocess.PIPE, env=env, text=True, bufsize=1)
        self.lines: "queue.Queue[str]" = queue.Queue()
        threading.Thread(target=self._pump, daemon=True).start()
        self.request("initialize", {"protocolVersion": "2025-06-18", "capabilities": {},
                                    "clientInfo": {"name": "bus-dm-check", "version": "1"}})
        self.notify("notifications/initialized")

    def _pump(self):
        for line in self.proc.stdout:
            self.lines.put(line)

    def notify(self, method, params=None):
        self.proc.stdin.write(json.dumps({"jsonrpc": "2.0", "method": method, "params": params or {}}) + "\n")
        self.proc.stdin.flush()

    def request(self, method, params):
        rid = self.next_id
        self.next_id += 1
        self.proc.stdin.write(json.dumps({"jsonrpc": "2.0", "id": rid, "method": method, "params": params}) + "\n")
        self.proc.stdin.flush()
        deadline = time.monotonic() + self.timeout
        while True:
            left = deadline - time.monotonic()
            if left <= 0:
                err = self.proc.stderr.read() if self.proc.poll() is not None else ""
                raise SystemExit(f"FAIL {self.handle}: no reply to {method} within {self.timeout}s {err.strip()}")
            try:
                msg = json.loads(self.lines.get(timeout=left))
            except queue.Empty:
                continue
            if msg.get("id") == rid:
                if "error" in msg:
                    raise SystemExit(f"FAIL {self.handle}: {method} error {msg['error']}")
                return msg["result"]

    def tool(self, name, args):
        res = self.request("tools/call", {"name": name, "arguments": args})
        text = "".join(c.get("text", "") for c in res.get("content", []) if c.get("type") == "text")
        if res.get("isError"):
            raise SystemExit(f"FAIL {self.handle}: {name} returned an error: {text}")
        try:
            return json.loads(text)
        except json.JSONDecodeError:
            return text

    def close(self):
        self.proc.terminate()
        try:
            self.proc.wait(timeout=5)
        except subprocess.TimeoutExpired:
            self.proc.kill()


def find_in(obj, needle):
    return needle in json.dumps(obj)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pm")
    ap.add_argument("lane")
    ap.add_argument("--grayboard", default=shutil.which("grayboard") or "grayboard")
    ap.add_argument("--timeout", type=float, default=20.0)
    a = ap.parse_args()
    token = f"bus-check-{int(time.time())}"
    lane = McpClient(a.grayboard, a.lane, a.timeout)
    pm = McpClient(a.grayboard, a.pm, a.timeout)
    try:
        for c in (lane, pm):  # bind explicitly: two processes from one cwd don't both bind BUS_IDENTITY at start
            # "already bound" is expected: the server may bind BUS_IDENTITY itself at start.
            print(f"{c.handle} bind (\"already bound\" is fine): {json.dumps(c.tool('bind', {'name': c.handle, 'create': True}))[:160]}")
        sent = pm.tool("dm_send", {"to": a.lane, "body": f"dispatch {token}: reply with ack"})
        print(f"pm -> {a.lane}: {json.dumps(sent)[:200]}")
        deadline = time.monotonic() + a.timeout
        inbox = None
        while time.monotonic() < deadline:
            inbox = lane.tool("dm_inbox", {})
            if find_in(inbox, token):
                break
            time.sleep(0.5)
        else:
            raise SystemExit(f"FAIL: {a.lane} never saw the dispatch in dm_inbox within {a.timeout}s: {inbox}")
        msg_id = next((m.get("message_id") for m in inbox.get("unanswered", []) if token in m.get("body", "")), None)
        reply = {"to": a.pm, "body": f"ack {token}"}
        if msg_id is not None:
            reply["parent_id"] = msg_id
        lane.tool("dm_send", reply)
        print(f"{a.lane} -> pm: ack")
        deadline = time.monotonic() + a.timeout
        while time.monotonic() < deadline:
            back = pm.tool("dm_inbox", {})
            if find_in(back, f"ack {token}"):
                print(f"OK: {a.pm} and {a.lane} exchanged a DM over grayboard")
                return 0
            time.sleep(0.5)
        raise SystemExit(f"FAIL: {a.pm} never saw the ack within {a.timeout}s")
    finally:
        pm.close()
        lane.close()


if __name__ == "__main__":
    sys.exit(main())
