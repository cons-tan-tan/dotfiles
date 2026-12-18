guardHook: ''
  run_guard() {
    jq --null-input --compact-output \
      --arg cwd "$TMPDIR" \
      --arg command "$1" \
      '{
        cwd: $cwd,
        hook_event_name: "PreToolUse",
        tool_name: "Bash",
        tool_input: {command: $command}
      }' \
      | ${guardHook.command}
  }

  check_safe() {
    local output
    output="$(run_guard "$1")"
    test "$output" = '{}'
  }

  check_deny() {
    local output
    output="$(run_guard "$1")"
    if ! jq -se --arg expected "''${2:-}" '
      length == 1 and (.[0].hookSpecificOutput |
        .permissionDecision == "deny"
        and ($expected == "" or (.permissionDecisionReason | contains($expected))))
    ' <<<"$output" >/dev/null; then
      printf 'unexpected guard response for %s: %s\n' "$1" "$output" >&2
      return 1
    fi
  }
''
