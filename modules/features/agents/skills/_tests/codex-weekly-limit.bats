#!/usr/bin/env bats

setup() {
  local repo_root=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
  script="$repo_root/agents/skills/codex-weekly-limit/scripts/weekly_limit.py"
  export HOME="$BATS_TEST_TMPDIR/home"
  export CODEX_HOME="$HOME/.codex"
  export CODEX_THREAD_ID=fixture
  export TZ=UTC
  export UV_CACHE_DIR="$BATS_TEST_TMPDIR/uv"
  local sessions="$CODEX_HOME/sessions/2000/01/01"
  mkdir -p "$sessions"
  log="$sessions/rollout-test-$CODEX_THREAD_ID.jsonl"
  snapshot=$(jq -cn '
    (now | floor) as $now | {
      type: "event_msg", timestamp: ($now | todate),
      payload: {type: "token_count", rate_limits: {
        limit_id: "codex",
        primary: {window_minutes: 300, used_percent: 95},
        secondary: {window_minutes: 10080, used_percent: 12.5, resets_at: ($now + 3600)}
      }}
    }')
}

run_snapshot() {
  run env -u SSL_CERT_FILE uv run --no-project --no-config --no-cache --offline \
    --python "$(command -v python3)" "$script"
}

assert_latest_rejected() {
  jq -c "., ($1)" <<<"$snapshot" >"$log"
  run_snapshot
  [ "$status" -eq 1 ]
  [ "$output" = "$2" ]
}

@test "a partial UTF-8 tail and another pool leave the last complete Codex snapshot intact" {
  jq -c '("x" * 65536), .,
    (.payload.rate_limits.limit_id = "other" | .payload.rate_limits.secondary.used_percent = 90)' <<<"$snapshot" >"$log"
  printf '{"payload":{"type":"token_count","rate_limits":"\342' >>"$log"
  run_snapshot
  [ "$status" -eq 0 ]
  jq -e --argjson event "$snapshot" '. == {
    source: "session",
    observed_at: ($event.timestamp | sub("Z$"; "+00:00")),
    remaining_percent: 87.5,
    resets_at: ($event.payload.rate_limits.secondary.resets_at | todate | sub("Z$"; "+00:00"))
  }' <<<"$output"
}

@test "only the latest Codex snapshot matters and overages leave zero remaining" {
  jq -c '(.timestamp = "invalid"), (.payload.rate_limits.secondary.used_percent = 105),
    ["rate_limits", "token_count"], {type: "event_msg", rate_limits: "token_count"},
    (.payload.rate_limits = [1]), ("x" * 65536)' <<<"$snapshot" >"$log"
  run_snapshot
  [ "$status" -eq 0 ]
  jq -e '.remaining_percent == 0' <<<"$output"
}

@test "a recent primary weekly window can omit its reset time" {
  jq -c '.timestamp = ((now - 840) | todate) |
    .payload.rate_limits.primary = {window_minutes: 10080, used_percent: 0}' <<<"$snapshot" >"$log"
  run_snapshot
  [ "$status" -eq 0 ]
  jq -e '.remaining_percent == 100 and has("resets_at") and .resets_at == null' <<<"$output"
}

@test "missing weekly usage only falls back within the latest snapshot" {
  for primary in '{window_minutes: 10080}' '{window_minutes: 10080, used_percent: null}'; do
    jq -c ".payload.rate_limits.primary = $primary" <<<"$snapshot" >"$log"
    run_snapshot
    [ "$status" -eq 0 ]
    jq -e '.remaining_percent == 87.5' <<<"$output"
  done
  assert_latest_rejected '.payload.rate_limits.primary = {window_minutes: 10080} |
    .payload.rate_limits.secondary.used_percent = null' "Codex did not report a weekly limit."
}

@test "missing, invalid and naive latest timestamps produce a diagnostic" {
  for edit in 'del(.timestamp)' '.timestamp = "invalid"' '.timestamp |= rtrimstr("Z")'; do
    assert_latest_rejected "$edit" "Invalid session snapshot timestamp."
  done
}

@test "invalid weekly usage never falls back to a secondary or older reading" {
  for usage in -1 1e999 true '"invalid"'; do
    assert_latest_rejected ".payload.rate_limits.primary = {window_minutes: 10080, used_percent: $usage}" "Invalid weekly usage percentage."
  done
}

@test "stale, future and already reset readings are rejected" {
  assert_latest_rejected '.timestamp = ((now - 960) | todate)' "Stale session snapshot. Try --live."
  assert_latest_rejected '.timestamp = ((now + 60) | todate)' "Stale session snapshot. Try --live."
  assert_latest_rejected '.payload.rate_limits.secondary.resets_at = (now - 60)' "Weekly reset has already passed."
  for reset in true false '"invalid"'; do
    assert_latest_rejected ".payload.rate_limits.secondary.resets_at = $reset" "Invalid weekly reset timestamp."
  done
}
