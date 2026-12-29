#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

pin_contents() {
  # Without context, git apply can replace the last matching line instead.
  printf 'header\n%s\nbaseline\n' "$1"
}

commit_pin() {
  pin_contents "$1" >managed-pin
  git add -- managed-pin
  git -c user.email=update-pins-test@example.invalid -c user.name='update-pins test' \
    commit --quiet -m "update-pins $1"
}

setup() {
  require_nix_fixture UPDATE_PINS_TEST_BIN 'packaged update-pins runner'
  bats_require_minimum_version 1.5.0
  init_test_repo "$BATS_TEST_TMPDIR/repo"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  cd "$BATS_TEST_TMPDIR/repo" || return
  commit_pin baseline

  UPDATE_PINS_TEST_LOG="$BATS_TEST_TMPDIR/update-pins.log"
  : >"$UPDATE_PINS_TEST_LOG"
  export UPDATE_PINS_TEST_LOG
}

@test "runner exposes package-owned targets and help" {
  run "$UPDATE_PINS_TEST_BIN" --list
  [ "$status" -eq 0 ]
  [ "$output" = $'alpha\tUpdate alpha fixture\nbeta\tUpdate beta fixture' ]

  run env PATH= "$UPDATE_PINS_TEST_BIN" --help
  [ "$status" -eq 0 ]
  [[ "$output" == "Usage: update-pins"* ]]
}

@test "runner dispatches one target with its declared argv" {
  run env PATH= "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 0 ]
  [ "$(<"$UPDATE_PINS_TEST_LOG")" = "alpha:fixed" ]
}

@test "runner clones only the selected worktree revision without tags" {
  local primary="$PWD" linked="$BATS_TEST_TMPDIR/linked" revision
  git worktree add --quiet --detach "$linked" HEAD
  cd "$linked" || return 1
  commit_pin selected
  git tag selected
  revision=$(git rev-parse HEAD)

  run env PATH= UPDATE_PINS_TEST_REVISION="$revision" UPDATE_PINS_TEST_TOUCH=alpha \
    "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 0 ]
  pin_contents changed | cmp - managed-pin
  pin_contents baseline | cmp - "$primary/managed-pin"
}

@test "runner refuses to apply changes after a branch switch at the same commit" {
  run --separate-stderr env UPDATE_PINS_TEST_SWITCH_REPO="$BATS_TEST_TMPDIR/repo" UPDATE_PINS_TEST_TOUCH=alpha \
    "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 1 ]
  [[ "$stderr" == *"checkout changed during update"* ]]
  [ "$(git branch --show-current)" = other ]
  pin_contents baseline | cmp - managed-pin
}

@test "runner rejects all unknown targets before starting an update" {
  run "$UPDATE_PINS_TEST_BIN" alpha missing
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown target: missing"* ]]
  [ ! -s "$UPDATE_PINS_TEST_LOG" ]
}

@test "runner stops before invoking an updater if git status fails" {
  local index="$BATS_TEST_TMPDIR/broken-index"
  printf 'broken\n' >"$index"
  run env GIT_INDEX_FILE="$index" "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 128 ]
  [[ "$output" == *"index"* ]]
  [ ! -s "$UPDATE_PINS_TEST_LOG" ]
}

@test "runner refuses untracked files even when Git hides them" {
  git config --global status.showUntrackedFiles no
  touch untracked
  run "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 2 ]
  [ "$output" = "update-pins: updating requires a clean worktree" ]
  [ ! -s "$UPDATE_PINS_TEST_LOG" ]
}

@test "runner updates every target in stable name order and preserves argument boundaries" {
  run "$UPDATE_PINS_TEST_BIN"
  [ "$status" -eq 0 ]
  [ "$(<"$UPDATE_PINS_TEST_LOG")" = $'alpha:fixed\nbeta:two words\nbeta:\nbeta:two\nlines' ]
}

configure_diff_display() {
  git config --global color.ui always
  git config --global diff.noprefix true
  git config --global diff.context 0
  export GIT_DIFF_OPTS=--unified=0
}

@test "check mode detects drift without changing the original worktree" {
  local report=$'update-pins: managed pins are out of date\n M managed-pin\n'
  configure_diff_display
  export UPDATE_PINS_TEST_TOUCH=alpha
  run --separate-stderr "$UPDATE_PINS_TEST_BIN" --check alpha
  [ "$status" -eq 1 ]
  [[ "$stderr" == "$report"* ]]
  pin_contents baseline | cmp - managed-pin
  [ "$(<"$UPDATE_PINS_TEST_LOG")" = "alpha:fixed" ]

  git apply - <<<"${stderr#"$report"}"
  pin_contents changed | cmp - managed-pin
}

@test "normal mode updates the intended line regardless of Git diff settings" {
  configure_diff_display
  export UPDATE_PINS_TEST_TOUCH=alpha
  run "$UPDATE_PINS_TEST_BIN" alpha
  [ "$status" -eq 0 ]
  pin_contents changed | cmp - managed-pin
}

@test "check mode isolates the clone from caller Git paths" {
  export UPDATE_PINS_TEST_TOUCH=alpha
  run env GIT_DIR="$PWD/.git" GIT_WORK_TREE="$PWD" "$UPDATE_PINS_TEST_BIN" --check alpha
  [ "$status" -eq 1 ]
  [[ "$output" == *" M managed-pin"* ]]
  pin_contents baseline | cmp - managed-pin
}

@test "normal mode discards changes when a later target fails" {
  export UPDATE_PINS_TEST_TOUCH=alpha
  export UPDATE_PINS_TEST_FAIL=beta
  run "$UPDATE_PINS_TEST_BIN" alpha beta
  [ "$status" -eq 42 ]
  pin_contents baseline | cmp - managed-pin
}
