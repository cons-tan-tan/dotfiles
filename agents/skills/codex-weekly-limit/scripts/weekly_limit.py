import argparse
import json
import math
import os
import subprocess
from datetime import UTC, datetime, timedelta
from glob import escape
from pathlib import Path
from threading import Timer

SESSION_TAIL_BYTES = 64 * 1024


def session_snapshot():
    thread = os.environ.get("CODEX_THREAD_ID")
    if not thread:
        return None
    home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
    pattern = f"*/*/*/rollout-*-{escape(thread)}.jsonl"
    path = next((home / "sessions").glob(pattern), None)
    if not path:
        return None

    with path.open("rb") as log:
        size = log.seek(0, os.SEEK_END)
        if size > SESSION_TAIL_BYTES:
            log.seek(size - SESSION_TAIL_BYTES)
            log.readline()  # The suffix may start in the middle of a JSON record.
            snapshot = latest_snapshot(log)
            if snapshot is not None:
                return snapshot
        log.seek(0)
        return latest_snapshot(log)


def latest_snapshot(log):
    latest = None
    for line in log:
        if b'"rate_limits"' not in line or b'"token_count"' not in line:
            continue
        try:
            event = json.loads(line)
        except (json.JSONDecodeError, UnicodeDecodeError):
            continue  # The current record may still be in flight.
        match event:
            case {
                "type": "event_msg",
                "payload": {
                    "type": "token_count",
                    "rate_limits": {"limit_id": "codex"} as limits,
                },
            }:
                latest = event.get("timestamp"), limits
    if latest is None:
        return None

    timestamp, limits = latest
    try:
        observed = datetime.fromisoformat(timestamp)
    except (TypeError, ValueError):
        observed = None
    if observed is None or observed.tzinfo is None:
        raise SystemExit("Invalid session snapshot timestamp.")
    return observed, limits


def live_limits():
    server = subprocess.Popen(
        ["codex", "app-server", "--stdio"],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        encoding="utf-8",
    )

    def send(**message):
        print(json.dumps(message), file=server.stdin, flush=True)

    def reply(request_id):
        assert server.stdout is not None
        for line in server.stdout:
            message = json.loads(line)
            if message.get("id") == request_id and "method" not in message:
                if "error" in message:
                    raise SystemExit("Codex App Server request failed.")
                return message["result"]
        raise SystemExit("Codex App Server closed before replying.")

    timeout = Timer(15, server.kill)
    timeout.start()
    try:
        with server:
            client = {"name": "codex_weekly_limit", "version": "1"}
            send(method="initialize", id=1, params={"clientInfo": client})
            reply(1)
            send(method="initialized")
            send(method="account/rateLimits/read", id=2)
            result = reply(2)
    finally:
        timeout.cancel()

    pools = result.get("rateLimitsByLimitId")
    limits = pools.get("codex") if pools else result.get("rateLimits")
    return limits if limits and limits.get("limitId") in (None, "codex") else {}


def weekly_limit(live):
    if live:
        limits = live_limits()
        observed = datetime.now(UTC)
        duration, usage, reset_at = "windowDurationMins", "usedPercent", "resetsAt"
    else:
        snapshot = session_snapshot()
        if not snapshot:
            raise SystemExit("No Codex snapshot for this thread. Try --live.")
        observed, limits = snapshot
        duration, usage, reset_at = "window_minutes", "used_percent", "resets_at"
        # Match RATE_LIMIT_STALE_THRESHOLD_MINUTES in the Codex TUI's /status.
        age = datetime.now(UTC) - observed
        if not timedelta() <= age <= timedelta(minutes=15):
            raise SystemExit("Stale session snapshot. Try --live.")

    for slot in ("primary", "secondary"):
        window = limits.get(slot)
        if not isinstance(window, dict) or window.get(duration) != 7 * 24 * 60:
            continue
        used = window.get(usage)
        if used is None:
            continue
        if type(used) not in (int, float) or not 0 <= used < math.inf:
            raise SystemExit("Invalid weekly usage percentage.")
        reset = window.get(reset_at)
        if reset is not None:
            try:
                if type(reset) not in (int, float):
                    raise TypeError
                if reset <= datetime.now(UTC).timestamp():
                    raise SystemExit("Weekly reset has already passed.")
                reset = datetime.fromtimestamp(reset).astimezone().isoformat()
            except (TypeError, ValueError, OverflowError, OSError):
                raise SystemExit("Invalid weekly reset timestamp.") from None
        return {
            "source": "live" if live else "session",
            "observed_at": observed.astimezone().isoformat(timespec="seconds"),
            "remaining_percent": max(0, 100 - used),
            "resets_at": reset,
        }
    raise SystemExit("Codex did not report a weekly limit.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--live", action="store_true", help="Query Codex App Server")
    print(json.dumps(weekly_limit(parser.parse_args().live)))
