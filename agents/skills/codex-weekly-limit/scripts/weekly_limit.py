import argparse
import json
import os
import subprocess
from datetime import UTC, datetime, timedelta
from glob import escape
from pathlib import Path
from threading import Timer


def session_snapshot():
    thread = os.environ.get("CODEX_THREAD_ID")
    if not thread:
        return None
    home = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
    pattern = f"*/*/*/rollout-*-{escape(thread)}.jsonl"
    path = next((home / "sessions").glob(pattern), None)
    if not path:
        return None

    latest = None
    with path.open("rb") as log:
        for line in log:
            if b'"rate_limits"' not in line or b'"token_count"' not in line:
                continue
            try:
                event = json.loads(line)
            except json.JSONDecodeError:
                continue  # The current record may still be in flight.
            if event.get("type") != "event_msg":
                continue
            payload = event["payload"]
            limits = payload.get("rate_limits") or {}
            if (
                payload.get("type") == "token_count"
                and limits.get("limit_id") == "codex"
            ):
                latest = datetime.fromisoformat(event["timestamp"]), limits
    return latest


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
        window = limits.get(slot) or {}
        if window.get(duration) != 7 * 24 * 60 or window.get(usage) is None:
            continue
        reset = window.get(reset_at)
        if reset is not None and reset <= datetime.now(UTC).timestamp():
            raise SystemExit("Weekly reset has already passed.")
        return {
            "source": "live" if live else "session",
            "observed_at": observed.astimezone().isoformat(timespec="seconds"),
            "remaining_percent": max(0, 100 - window[usage]),
            "resets_at": datetime.fromtimestamp(reset).astimezone().isoformat()
            if reset
            else None,
        }
    raise SystemExit("Codex did not report a weekly limit.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--live", action="store_true", help="Query Codex App Server")
    print(json.dumps(weekly_limit(parser.parse_args().live)))
