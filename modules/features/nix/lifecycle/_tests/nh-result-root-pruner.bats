#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture NH_RESULT_ROOT_PRUNER_BIN "nh result root pruner"
  PRUNER=$NH_RESULT_ROOT_PRUNER_BIN
  export NH_GCROOTS_DIR="$BATS_TEST_TMPDIR/gcroots"
  mkdir -p "$NH_GCROOTS_DIR" "$BATS_TEST_TMPDIR/project/.direnv"
}

make_result_root() {
  local name=$1
  local age=$2
  local result="${3:-$BATS_TEST_TMPDIR/project}/$name"

  ln -s /nix/store/test-output "$result"
  touch -h -d "$age" "$result"
  ln -s "$result" "$NH_GCROOTS_DIR/$name"
}

@test "removes stale result and result-* symlinks" {
  make_result_root result "8 days ago"
  make_result_root result-dev "8 days ago"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ ! -L "$BATS_TEST_TMPDIR/project/result" ]
  [ ! -L "$BATS_TEST_TMPDIR/project/result-dev" ]
  [ -L "$NH_GCROOTS_DIR/result" ]
  [ -L "$NH_GCROOTS_DIR/result-dev" ]
}

@test "keeps recent result symlinks" {
  make_result_root result "1 day ago"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -L "$BATS_TEST_TMPDIR/project/result" ]
}

@test "dry-run reports but keeps stale result symlinks" {
  make_result_root result "8 days ago"

  run "$PRUNER" --keep-minutes 10080 --dry-run

  [ "$status" -eq 0 ]
  [[ "$output" == *"would remove $BATS_TEST_TMPDIR/project/result"* ]]
  [ -L "$BATS_TEST_TMPDIR/project/result" ]
}

@test "ignores direnv and non-result roots" {
  local direnv_root="$BATS_TEST_TMPDIR/project/.direnv/flake-profile"
  local direnv_result="$BATS_TEST_TMPDIR/project/.direnv/result"
  local layout_result="$BATS_TEST_TMPDIR/project/direnv/layouts/dev/result-dev"
  local current_home="$BATS_TEST_TMPDIR/project/current-home"

  mkdir -p "$(dirname "$layout_result")"
  ln -s /nix/store/test-direnv "$direnv_root"
  ln -s /nix/store/test-direnv-result "$direnv_result"
  ln -s /nix/store/test-layout-result "$layout_result"
  ln -s /nix/store/test-home "$current_home"
  touch -h -d "30 days ago" "$direnv_root" "$direnv_result" "$layout_result" "$current_home"
  ln -s "$direnv_root" "$NH_GCROOTS_DIR/direnv"
  ln -s "$direnv_result" "$NH_GCROOTS_DIR/direnv-result"
  ln -s "$layout_result" "$NH_GCROOTS_DIR/layout-result"
  ln -s "$current_home" "$NH_GCROOTS_DIR/current-home"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -L "$direnv_root" ]
  [ -L "$direnv_result" ]
  [ -L "$layout_result" ]
  [ -L "$current_home" ]
}

@test "keeps direnv results reached through parent aliases" {
  local project="$BATS_TEST_TMPDIR/project"
  mkdir -p "$project/direnv/layouts"
  ln -s "$project/.direnv" "$project/hidden"
  ln -s "$project/direnv/layouts" "$project/layouts"
  make_result_root result "8 days ago" "$project/hidden"
  make_result_root result-dev "8 days ago" "$project/layouts"

  run "$PRUNER" --dry-run
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  run "$PRUNER"
  [ "$status" -eq 0 ]
  [ -L "$project/.direnv/result" ]
  [ -L "$project/direnv/layouts/result-dev" ]
}

@test "removes ordinary results through a parent alias and reports the registered path" {
  local parent="$BATS_TEST_TMPDIR/project/"$'.direnv\n'
  local alias_path="$BATS_TEST_TMPDIR/alias"
  mkdir "$parent"
  ln -s "$parent" "$alias_path"
  make_result_root result "8 days ago" "$alias_path"

  run "$PRUNER" --dry-run
  [ "$status" -eq 0 ]
  [ "$output" = "would remove $alias_path/result" ]
  [ -L "$parent/result" ]

  run "$PRUNER"
  [ "$status" -eq 0 ]
  [ "$output" = "removed $alias_path/result" ]
  [ ! -L "$parent/result" ]
}

@test "ignores result links that do not point directly into the Nix store" {
  local arbitrary="$BATS_TEST_TMPDIR/project/result"
  local nested="$BATS_TEST_TMPDIR/project/result-dev"

  ln -s /tmp/not-a-store-path "$arbitrary"
  ln -s /nix/store/test-output/bin/tool "$nested"
  touch -h -d "30 days ago" "$arbitrary" "$nested"
  ln -s "$arbitrary" "$NH_GCROOTS_DIR/arbitrary"
  ln -s "$nested" "$NH_GCROOTS_DIR/nested"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -L "$arbitrary" ]
  [ -L "$nested" ]
}

@test "skips dangling registrations and remains idempotent" {
  local dangling="$BATS_TEST_TMPDIR/project/result"

  ln -s "$dangling" "$NH_GCROOTS_DIR/first-dangling"
  make_result_root result-dev "8 days ago"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ ! -L "$BATS_TEST_TMPDIR/project/result-dev" ]

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
}

@test "a trailing newline in a registration cannot select a different link" {
  make_result_root result "8 days ago"
  local result="$BATS_TEST_TMPDIR/project/result"
  ln -sfnT "$result"$'\n' "$NH_GCROOTS_DIR/result"

  run "$PRUNER" --dry-run
  [ "$status" -eq 0 ]
  [ -z "$output" ]

  run "$PRUNER"
  [ "$status" -eq 0 ]
  [ -L "$result" ]
}

@test "reports the exact result-* path when it ends in a newline" {
  local name=$'result-dev\n'
  make_result_root "$name" "8 days ago"

  "$PRUNER" >"$BATS_TEST_TMPDIR/report"

  [ ! -L "$BATS_TEST_TMPDIR/project/$name" ]
  printf 'removed %s\n' "$BATS_TEST_TMPDIR/project/$name" | cmp - "$BATS_TEST_TMPDIR/report"
}

@test "ignores relative registry destinations" {
  make_result_root result "8 days ago"
  rm "$NH_GCROOTS_DIR/result"
  ln -s ../project/result "$NH_GCROOTS_DIR/result"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -L "$BATS_TEST_TMPDIR/project/result" ]
}

@test "keeps result links not owned by the effective user" {
  make_result_root result "8 days ago"
  write_bash_stub "$BATS_TEST_TMPDIR/id" <<'SH'
printf '99999\n'
SH

  run env NH_ID_BIN="$BATS_TEST_TMPDIR/id" "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -L "$BATS_TEST_TMPDIR/project/result" ]
}

prepare_stat_race() {
  make_result_root result "8 days ago"
  export NH_STAT_BIN="$BATS_TEST_TMPDIR/stat"
  export RACE_TARGET="$BATS_TEST_TMPDIR/project/result"
  export FIRST_STAT="$BATS_TEST_TMPDIR/first-stat"
}

@test "keeps a result link replaced during cleanup" {
  prepare_stat_race
  write_bash_stub "$NH_STAT_BIN" <<'SH'
set -eu
if [[ -e $FIRST_STAT ]]; then
  ln -sfnT /nix/store/new-output "$RACE_TARGET"
fi
touch "$FIRST_STAT"
exec stat "$@"
SH

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [[ "$output" == *"skipped changed result link: $RACE_TARGET"* ]]
  [ "$(readlink "$RACE_TARGET")" = "/nix/store/new-output" ]
}

@test "skipping a different inode after the last stat is a successful no-op" {
  prepare_stat_race
  ln -s /nix/store/test-output "$RACE_TARGET.next"
  touch -h -r "$RACE_TARGET" "$RACE_TARGET.next"
  local replacement
  replacement=$(stat --format '%i' "$RACE_TARGET.next")
  write_bash_stub "$NH_STAT_BIN" <<'SH'
set -eu
stat "$@"
if [[ -e $FIRST_STAT ]]; then
  mv -Tf "$RACE_TARGET.next" "$RACE_TARGET"
else
  touch "$FIRST_STAT"
fi
SH

  run "$PRUNER" --keep-minutes 10080

  [ "$(stat --format '%i' "$RACE_TARGET")" = "$replacement" ]
  [ "$status" -eq 0 ]
  [[ "$output" != *"removed "* ]]
}

@test "never deletes a regular file named result" {
  local result="$BATS_TEST_TMPDIR/project/result"

  printf 'keep me\n' >"$result"
  touch -d "30 days ago" "$result"
  ln -s "$result" "$NH_GCROOTS_DIR/result"

  run "$PRUNER" --keep-minutes 10080

  [ "$status" -eq 0 ]
  [ -f "$result" ]
  [ "$(cat "$result")" = "keep me" ]
}

@test "rejects invalid retention values" {
  run "$PRUNER" --keep-minutes 0

  [ "$status" -eq 2 ]
  [[ "$output" == *"--keep-minutes must be a positive integer"* ]]
}

@test "rejects a missing retention value and unknown arguments" {
  run "$PRUNER" --keep-minutes

  [ "$status" -eq 2 ]
  [[ "$output" == *"--keep-minutes requires a value"* ]]

  run "$PRUNER" --unknown

  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown argument: --unknown"* ]]
}

@test "succeeds when the gcroot registry is absent" {
  run env NH_GCROOTS_DIR="$BATS_TEST_TMPDIR/missing" "$PRUNER"

  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "fails when find cannot read the gcroot registry" {
  chmod u-r "$NH_GCROOTS_DIR"
  if [[ -r $NH_GCROOTS_DIR ]]; then
    chmod u+r "$NH_GCROOTS_DIR"
    skip "the current user can still read the registry"
  fi

  run env LC_ALL=C "$PRUNER"
  chmod u+r "$NH_GCROOTS_DIR"

  [[ "$output" == *"find:"*"$NH_GCROOTS_DIR"*": Permission denied"* ]]
  [ "$status" -ne 0 ]
}
