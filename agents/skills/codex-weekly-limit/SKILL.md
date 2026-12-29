---
name: codex-weekly-limit
description: Check the remaining percentage and reset time of the Codex weekly limit.
---

# Codex weekly limit

Run `uv run <skill-dir>/scripts/weekly_limit.py` using this skill's absolute path. It uses the latest Codex quota snapshot in the current thread's log.

For a fresh reading or if the local check fails, use `--live` to query the signed-in CLI's [App Server](https://developers.openai.com/codex/app-server/). Skip this network request when working offline.

Report the percentage remaining and next reset with its time zone. Include the observation time for a session reading. If a value is unavailable, say so.
