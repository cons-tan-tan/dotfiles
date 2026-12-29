#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture SHELLFIRM_UPDATE_TEST_FIXTURE 'shellfirm updater dependencies'
}

run_updater() {
  repo="$BATS_TEST_TMPDIR/repo"
  local stubs="$BATS_TEST_TMPDIR/stubs"
  local source="$BATS_TEST_TMPDIR/upstream"
  calls="$BATS_TEST_TMPDIR/calls"
  package_dir=modules/features/agents/base/_packages/shellfirm
  guard_dir=modules/features/agents/base/_packages/command-guard
  mkdir -p "$repo/$package_dir" "$repo/$guard_dir" "$stubs" "$source/shellfirm"
  init_test_repo "$repo"
  printf '[package]\nname = "shellfirm"\nversion = "%s"\n' "$1" >"$source/Cargo.toml"
  cat >"$source/shellfirm/Cargo.toml" <<'TOML'
], optional = true }
uuid = { version = "1", features = ["v4"] }
ratatui = { version = "0.29", optional = true }
crossterm = { version = "0.28", optional = true }
tui-input = { version = "0.13", optional = true }
[target.'cfg(unix)'.dependencies]
libc = "0.2"
TOML
  cp "$DOTFILES_TEST_REPO_ROOT/$package_dir/ratatui-0.30.patch" "$repo/$package_dir/"
  printf 'old package lock\n' >"$repo/$package_dir/Cargo.lock"
  printf '{}\n' >"$repo/$package_dir/pin.json"
  printf '[dependencies]\nshellfirm = { version = "=1.0.0", default-features = false }\n' \
    >"$repo/$guard_dir/Cargo.toml"
  printf 'old guard lock\n' >"$repo/$guard_dir/Cargo.lock"

  write_bash_stub "$stubs/gh-api-get" <<'SH'
printf '{"tag_name":"v2.0.0"}\n'
SH
  write_bash_stub "$stubs/nix" <<'SH'
jq -n --arg storePath "$UPDATE_SOURCE" '{storePath: $storePath}'
SH
  write_bash_stub "$stubs/cargo" <<'SH'
set -euo pipefail
printf 'cargo' >>"$UPDATE_CALLS"
printf ' <%s>' "$@" >>"$UPDATE_CALLS"
printf '\n' >>"$UPDATE_CALLS"
if [[ $1 == metadata ]]; then
  exec jq -n --arg version "$UPDATE_SOURCE_VERSION" \
    '{packages: [{name: "shellfirm", source: null, version: $version}]}'
fi
manifest=
while (($# > 0)); do
  if [[ $1 == --manifest-path ]]; then
    manifest=$2
    break
  fi
  shift
done
if [[ $manifest == */source/Cargo.toml ]]; then
  rg -F 'ratatui = { version = "0.30.2", optional = true }' \
    "${manifest%/*}/shellfirm/Cargo.toml"
  printf 'candidate package lock\n' >"${manifest%/*}/Cargo.lock"
else
  printf 'updated guard lock\n' >"${manifest%/*}/Cargo.lock"
fi
SH
  write_bash_stub "$stubs/nix-update" <<'SH'
set -euo pipefail
printf 'nix-update' >>"$UPDATE_CALLS"
printf ' <%s>' "$@" >>"$UPDATE_CALLS"
printf '\n' >>"$UPDATE_CALLS"
[[ $(<"$UPDATE_PACKAGE_LOCK") == 'candidate package lock' ]]
SH

  run env \
    PATH="$stubs:$PATH" \
    UPDATE_CALLS="$calls" \
    UPDATE_PACKAGE_LOCK="$repo/$package_dir/Cargo.lock" \
    UPDATE_SOURCE="$source" \
    UPDATE_SOURCE_VERSION="$1" \
    bash -c 'cd "$1" && exec bash "$2"' _ "$repo" \
    "$DOTFILES_TEST_REPO_ROOT/modules/features/agents/base/_scripts/update-shellfirm.sh"
}

@test "shellfirm updater prepares the candidate lock before nix-update builds it" {
  run_updater 2.0.0
  [ "$status" -eq 0 ]
  [ "$(<"$repo/$package_dir/Cargo.lock")" = 'candidate package lock' ]
  rg -F 'shellfirm = { version = "=2.0.0", default-features = false }' \
    "$repo/$guard_dir/Cargo.toml"
  [ "$(<"$repo/$guard_dir/Cargo.lock")" = 'updated guard lock' ]
  local commands
  mapfile -t commands <"$calls"
  [ "${#commands[@]}" -eq 4 ]
  [[ ${commands[0]} == 'cargo <update>'* ]]
  [[ ${commands[1]} == 'cargo <metadata> <--locked> <--offline> <--no-deps> <--format-version> <1> <--manifest-path> <'*'/source/Cargo.toml>' ]]
  [[ ${commands[2]} == nix-update*'<--version> <2.0.0>'* ]]
  [[ ${commands[3]} == 'cargo <update>'* ]]
}

@test "shellfirm updater rejects a source version that disagrees with the release tag" {
  run_updater 1.9.0
  [ "$status" -eq 1 ]
  [[ "$output" == *"shellfirm: expected one local shellfirm package at version 2.0.0"* ]]
  printf 'old package lock\n' | cmp - "$repo/$package_dir/Cargo.lock"
  printf 'old guard lock\n' | cmp - "$repo/$guard_dir/Cargo.lock"
  [[ $(<"$calls") != *nix-update* ]]
}
