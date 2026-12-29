#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture BEE_UPDATE_TEST_FIXTURE 'bee updater dependencies'
  export UPDATE_CALLS="$BATS_TEST_TMPDIR/calls"
  export UPDATE_METADATA="$BATS_TEST_TMPDIR/metadata.json"
  repo="$BATS_TEST_TMPDIR/repo"
  stubs="$BATS_TEST_TMPDIR/stubs"
  pins=.tack/pins.toml
  mkdir -p "$repo/$(dirname "$pins")" "$stubs"
  init_test_repo "$repo"
  cat >"$repo/$pins" <<'TOML'
[inputs.bee-src]
url = "github:nulab/bee/v1.0.0"

[inputs.other]
url = "github:nulab/bee/v1.0.0"
TOML
  jq -n '{version: "2.0.0"}' >"$UPDATE_METADATA"

  write_bash_stub "$stubs/nix" <<'SH'
if [[ ${1:-} == store ]]; then
  jq -n --arg storePath "$UPDATE_METADATA" '{storePath: $storePath}'
  exit 0
fi
exit 1
SH
  write_bash_stub "$stubs/tack" <<'SH'
printf 'tack' >>"$UPDATE_CALLS"
printf ' <%s>' "$@" >>"$UPDATE_CALLS"
printf '\n' >>"$UPDATE_CALLS"
SH
  write_bash_stub "$stubs/npm" <<'SH'
printf 'npm' >>"$UPDATE_CALLS"
printf ' <%s>' "$@" >>"$UPDATE_CALLS"
printf '\n' >>"$UPDATE_CALLS"
if [[ -n ${UPDATE_NPM_STATUS:-} ]]; then
  exit "$UPDATE_NPM_STATUS"
fi
node_dir=$3
mkdir -p "$node_dir"
jq '{dependencies: {"@nulab/bee": .version}}' "$UPDATE_METADATA" >"$node_dir/package.json"
jq '{lockfileVersion: 3, packages: {
  "": ., "node_modules/@nulab/bee": {version: .dependencies["@nulab/bee"]}
}}' "$node_dir/package.json" >"$node_dir/package-lock.json"
SH
}

run_updater() {
  run env PATH="$stubs:$PATH" bash -c 'cd "$1" && exec bash "$2"' _ "$repo" \
    "$DOTFILES_TEST_REPO_ROOT/modules/features/agents/bee/_scripts/update.sh"
}

@test "bee updater pins npm dependencies and skills to the same release" {
  run_updater
  [ "$status" -eq 0 ]
  [ "$(yq -r '.inputs.bee-src.url' "$repo/$pins")" = github:nulab/bee/v2.0.0 ]
  [ "$(yq -r '.inputs.other.url' "$repo/$pins")" = github:nulab/bee/v1.0.0 ]
  [ "$(<"$UPDATE_CALLS")" = $'npm <install> <--prefix> <modules/features/agents/bee/_packages/bee/node> <--package-lock-only> <--ignore-scripts> <--no-audit> <--no-fund> <--save-exact> <@nulab/bee@2.0.0>\ntack <update> <bee-src>' ]
}

@test "bee updater accepts an npm no-op only for the already pinned release" {
  run_updater
  [ "$status" -eq 0 ]

  export UPDATE_NPM_STATUS=0
  run_updater
  [ "$status" -eq 0 ]

  : >"$UPDATE_CALLS"
  jq -n '{version: "3.0.0"}' >"$UPDATE_METADATA"
  run_updater
  [ "$status" -eq 1 ]
  [ "$output" = "bee: npm did not pin @nulab/bee to 3.0.0" ]
  [ "$(yq -r '.inputs.bee-src.url' "$repo/$pins")" = github:nulab/bee/v2.0.0 ]
  run rg '^tack' "$UPDATE_CALLS"
  [ "$status" -eq 1 ]
}

@test "bee updater rejects invalid release metadata before changing inputs" {
  jq -n '{version: "not-a-version"}' >"$UPDATE_METADATA"
  run_updater
  [ "$status" -ne 0 ]
  [[ "$output" == *"bee: unsupported release version"* ]]
  [ "$(yq -r '.inputs.bee-src.url' "$repo/$pins")" = github:nulab/bee/v1.0.0 ]
  [ ! -e "$UPDATE_CALLS" ]
}

@test "bee updater rejects a missing pin even when another pin has its URL" {
  yq -i -o toml 'del(.inputs.bee-src)' "$repo/$pins"
  run_updater
  [ "$status" -ne 0 ]
  [ "$(yq -r '.inputs.other.url' "$repo/$pins")" = github:nulab/bee/v1.0.0 ]
  [ ! -e "$UPDATE_CALLS" ]
}

@test "bee updater does not advance skills when npm resolution fails" {
  export UPDATE_NPM_STATUS=1
  run_updater
  [ "$status" -ne 0 ]
  [ "$(yq -r '.inputs.bee-src.url' "$repo/$pins")" = github:nulab/bee/v1.0.0 ]
  run rg '^tack' "$UPDATE_CALLS"
  [ "$status" -eq 1 ]
}
