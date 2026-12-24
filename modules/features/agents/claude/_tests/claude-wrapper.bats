#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/agents/claude/_packages/claude-code/claude-wrapper.sh"
  export TEST_TMPDIR="$BATS_TEST_TMPDIR"

  write_bash_stub "$TEST_TMPDIR/claude" <<'SH'
printf 'path:%s\n' "$PATH" >"$TEST_TMPDIR/result"
printf 'arg:%s\n' "$@" >>"$TEST_TMPDIR/result"
SH
}

run_wrapper() {
  run env \
    CLAUDE_BASE="$TEST_TMPDIR/claude" \
    NODE_BIN=/nix/store/node/bin \
    HERDR_PLUGIN=/nix/store/herdr-plugin \
    "$@" \
    bash "$SCRIPT" user-arg
}

@test "runs Claude with the default effort without Herdr" {
  run_wrapper HERDR_ENV=0

  [ "$status" -eq 0 ]
  grep -F "path:/nix/store/node/bin:" "$TEST_TMPDIR/result"
  [ "$(grep -c '^arg:' "$TEST_TMPDIR/result")" -eq 3 ]
  grep -Fx "arg:--effort" "$TEST_TMPDIR/result"
  grep -Fx "arg:xhigh" "$TEST_TMPDIR/result"
  grep -Fx "arg:user-arg" "$TEST_TMPDIR/result"
}

@test "adds the Herdr plugin only inside Herdr" {
  run_wrapper HERDR_ENV=1

  [ "$status" -eq 0 ]
  [ "$(grep '^arg:' "$TEST_TMPDIR/result")" = $'arg:--effort\narg:xhigh\narg:--plugin-dir\narg:/nix/store/herdr-plugin\narg:user-arg' ]
}

@test "Nix package pins the Claude child Node path and Herdr plugin" {
  require_nix_fixture CLAUDE_WRAPPER_TEST_PACKAGE "Claude wrapper"

  run env HERDR_ENV=1 \
    "$CLAUDE_WRAPPER_TEST_PACKAGE/bin/claude" package-arg

  [ "$status" -eq 0 ]
  grep -E '^path:/nix/store/.+-nodejs-.+/bin:' "$TEST_TMPDIR/result"
  grep -Fx "arg:--effort" "$TEST_TMPDIR/result"
  grep -Fx "arg:xhigh" "$TEST_TMPDIR/result"
  grep -Fx "arg:--plugin-dir" "$TEST_TMPDIR/result"
  grep -E '^arg:/nix/store/.+-herdr-plugin-fixture$' "$TEST_TMPDIR/result"
  grep -Fx "arg:package-arg" "$TEST_TMPDIR/result"

}
