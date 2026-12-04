#!/usr/bin/env python3
"""Devbox idle publisher.

Runs once a minute from its systemd timer and publishes <namespace>/Idle (0 or 1) with dimension
InstanceId. A CloudWatch alarm stops the instance once Idle is 1, so the box decides when it is
idle and CloudWatch does the stop (audited in CloudTrail and the alarm history).

Idle is 1 only when all three hold:
  - no interactive session for IDLE_AFTER_SECONDS: no ssm-session-worker process (every way in
    is Session Manager: shells, AWS-StartSSHSession, editor remotes over SSH) and no established
    TCP connection to sshd on port 22;
  - no 5-minute CPU average at or above CPU_BUSY_PERCENT for IDLE_AFTER_SECONDS, so detached
    lanes that are working keep the box up;
  - uptime of at least IDLE_AFTER_SECONDS, so a fresh start is never idle.

CPU alone can't tell an attached, working human from an empty box: both sit near 1%.

Configuration comes from the environment the systemd unit sets: DEVBOX_INSTANCE_ID, AWS_REGION,
DEVBOX_METRIC_NAMESPACE, DEVBOX_IDLE_AFTER_SECONDS, DEVBOX_CPU_BUSY_PERCENT.

State lives in $STATE_DIRECTORY/state.json and resets when the boot id changes. Each tick logs
one line to the journal with every input to the decision. `--explain` prints that line and
publishes nothing.
"""

import argparse
import json
import os
import sys
import time
from pathlib import Path

import boto3

NAMESPACE = os.environ.get("DEVBOX_METRIC_NAMESPACE", "Devbox")
IDLE_AFTER_SECONDS = int(os.environ.get("DEVBOX_IDLE_AFTER_SECONDS", str(2 * 3600)))
CPU_BUSY_PERCENT = float(os.environ.get("DEVBOX_CPU_BUSY_PERCENT", "2"))
CPU_WINDOW_SECONDS = 300
# Samples older than the window are kept one extra tick, so timer jitter never
# leaves the oldest kept sample short of the window.
CPU_KEEP_SECONDS = CPU_WINDOW_SECONDS + 90
SSHD_PORT = 22
SESSION_WORKER = "ssm-session-worker"
TCP_ESTABLISHED = "01"
DEFAULT_STATE_DIRECTORY = "/var/lib/devbox-idle"


def boot_id() -> str:
    return Path("/proc/sys/kernel/random/boot_id").read_text().strip()


def uptime_seconds() -> float:
    return float(Path("/proc/uptime").read_text().split()[0])


def cpu_counters() -> tuple[int, int]:
    """(total, idle) jiffies from /proc/stat; idle includes iowait."""
    fields = [int(v) for v in Path("/proc/stat").read_text().splitlines()[0].split()[1:9]]
    return sum(fields), fields[3] + fields[4]


def session_workers() -> int:
    count = 0
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            argv0 = (proc / "cmdline").read_bytes().split(b"\0", 1)[0]
        except OSError:
            continue  # the process exited mid-scan
        if os.path.basename(argv0.decode(errors="replace")) == SESSION_WORKER:
            count += 1
    return count


def sshd_connections() -> int:
    count = 0
    for table in ("/proc/net/tcp", "/proc/net/tcp6"):
        for line in Path(table).read_text().splitlines()[1:]:
            cols = line.split()
            local_port = int(cols[1].rsplit(":", 1)[1], 16)
            if local_port == SSHD_PORT and cols[3] == TCP_ESTABLISHED:
                count += 1
    return count


def load_state(path: Path, current_boot: str, now: float) -> dict:
    try:
        state = json.loads(path.read_text())
    except FileNotFoundError:
        state = {}
    if state.get("boot_id") != current_boot:
        # A new boot starts both clocks at the first tick; the uptime check
        # covers the minute before it.
        state = {"boot_id": current_boot, "last_session": now, "last_busy": now, "cpu_samples": []}
    return state


def cpu_window_percent(samples: list[list[float]]) -> float | None:
    """CPU % from the newest sample at least one window old to now; None until one exists."""
    t1, total1, idle1 = samples[-1]
    old = [s for s in samples if t1 - s[0] >= CPU_WINDOW_SECONDS - 30]
    if not old:
        return None
    t0, total0, idle0 = old[-1]
    if total1 == total0:
        return None
    return 100.0 * (1 - (idle1 - idle0) / (total1 - total0))


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--explain", action="store_true", help="print the decision; publish nothing")
    args = parser.parse_args()

    # systemd sets STATE_DIRECTORY; a hand `--explain` run reads the same file.
    state_path = Path(os.environ.get("STATE_DIRECTORY", DEFAULT_STATE_DIRECTORY)) / "state.json"

    now = time.time()
    state = load_state(state_path, boot_id(), now)

    workers, sshd = session_workers(), sshd_connections()
    if workers or sshd:
        state["last_session"] = now

    total, idle = cpu_counters()
    samples = [s for s in state["cpu_samples"] if now - s[0] <= CPU_KEEP_SECONDS] + [[now, total, idle]]
    state["cpu_samples"] = samples
    cpu = cpu_window_percent(samples)
    if cpu is not None and cpu >= CPU_BUSY_PERCENT:
        state["last_busy"] = now

    uptime = uptime_seconds()
    since_session = now - state["last_session"]
    since_busy = now - state["last_busy"]
    is_idle = (
        uptime >= IDLE_AFTER_SECONDS
        and since_session >= IDLE_AFTER_SECONDS
        and since_busy >= IDLE_AFTER_SECONDS
    )

    cpu_text = "warming" if cpu is None else f"{cpu:.2f}%"
    print(
        f"idle={int(is_idle)} ssm_session_workers={workers} sshd_connections={sshd} "
        f"cpu_5m={cpu_text} since_session={since_session:.0f}s since_busy={since_busy:.0f}s "
        f"uptime={uptime:.0f}s threshold={IDLE_AFTER_SECONDS}s"
    )
    if args.explain:
        return 0

    tmp = state_path.with_suffix(".tmp")
    tmp.write_text(json.dumps(state))
    tmp.replace(state_path)

    dimensions = [{"Name": "InstanceId", "Value": os.environ["DEVBOX_INSTANCE_ID"]}]
    metrics = [
        {"MetricName": "Idle", "Value": float(is_idle), "Unit": "Count"},
        {"MetricName": "ActiveSessions", "Value": float(workers + sshd), "Unit": "Count"},
    ]
    if cpu is not None:
        metrics.append({"MetricName": "CpuPercent5m", "Value": cpu, "Unit": "Percent"})
    boto3.client("cloudwatch", region_name=os.environ["AWS_REGION"]).put_metric_data(
        Namespace=NAMESPACE,
        MetricData=[{**m, "Dimensions": dimensions, "Timestamp": now} for m in metrics],
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
