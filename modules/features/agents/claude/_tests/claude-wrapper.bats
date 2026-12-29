#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture CLAUDE_WRAPPER_TEST_PACKAGE 'Packaged Claude wrapper'
  require_nix_fixture CLAUDE_HERDR_PLUGIN_TEST 'Herdr plugin fixture'
}

assert_claude_args() {
  local herdr_env=$1
  shift
  local -a user_args=('two words' last)
  run env PATH=/nonexistent HERDR_ENV="$herdr_env" \
    "$CLAUDE_WRAPPER_TEST_PACKAGE/bin/claude" "${user_args[@]}"
  [ "$status" -eq 0 ]
  printf '%s\0' "$@" "${user_args[@]}" | cmp - "$BATS_TEST_TMPDIR/argv"
}

@test "runs Claude with the default effort without Herdr" {
  assert_claude_args 0 --effort xhigh
}

@test "adds the Herdr plugin only inside Herdr" {
  assert_claude_args 1 --effort xhigh --plugin-dir "$CLAUDE_HERDR_PLUGIN_TEST"
}
