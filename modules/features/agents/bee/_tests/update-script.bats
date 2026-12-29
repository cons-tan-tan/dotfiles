#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture BEE_UPDATE_TEST_BIN 'Packaged Bee updater'
  export UPDATE_CALLS="$BATS_TEST_TMPDIR/calls"
  export UPDATE_METADATA="$BATS_TEST_TMPDIR/metadata.json"
  local repo="$BATS_TEST_TMPDIR/repo"
  pins=.tack/pins.toml
  init_test_repo "$repo"
  cd "$repo" || return 1
  mkdir -p .tack
  cat >"$pins" <<'TOML'
[inputs.bee-src]
url = "github:nulab/bee/v1.0.0"

[inputs.other]
url = "github:nulab/bee/v1.0.0"
TOML
  jq -n '{version: "2.0.0"}' >"$UPDATE_METADATA"
}

run_updater() {
  run env PATH= "$BEE_UPDATE_TEST_BIN"
}

@test "bee updater pins npm dependencies and skills to the same release" {
  run_updater
  [ "$status" -eq 0 ]
  [ "$(yq -r '.inputs.bee-src.url' "$pins")" = github:nulab/bee/v2.0.0 ]
  [ "$(yq -r '.inputs.other.url' "$pins")" = github:nulab/bee/v1.0.0 ]
  jq -es '
    . == [
      ["npm", "install", "--prefix", "modules/features/agents/bee/_packages/bee/node",
       "--package-lock-only", "--ignore-scripts", "--no-audit", "--no-fund", "--save-exact", "@nulab/bee@2.0.0"],
      ["tack", "update", "bee-src", "github:nulab/bee/v2.0.0"]
    ]
  ' "$UPDATE_CALLS"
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
  [ "$(yq -r '.inputs.bee-src.url' "$pins")" = github:nulab/bee/v2.0.0 ]
  jq -es 'map(.[0]) == ["npm"]' "$UPDATE_CALLS"
}

@test "bee updater rejects invalid release metadata before changing inputs" {
  jq -n '{version: "not-a-version"}' >"$UPDATE_METADATA"
  run_updater
  [ "$status" -ne 0 ]
  [[ "$output" == *"bee: unsupported release version"* ]]
  [ "$(yq -r '.inputs.bee-src.url' "$pins")" = github:nulab/bee/v1.0.0 ]
  [ ! -e "$UPDATE_CALLS" ]
}

@test "bee updater rejects a missing pin even when another pin has its URL" {
  yq -i -o toml 'del(.inputs.bee-src)' "$pins"
  run_updater
  [ "$status" -ne 0 ]
  [ "$(yq -r '.inputs.other.url' "$pins")" = github:nulab/bee/v1.0.0 ]
  [ ! -e "$UPDATE_CALLS" ]
}

@test "bee updater does not advance skills when npm resolution fails" {
  export UPDATE_NPM_STATUS=1
  run_updater
  [ "$status" -ne 0 ]
  [ "$(yq -r '.inputs.bee-src.url' "$pins")" = github:nulab/bee/v1.0.0 ]
  jq -es 'map(.[0]) == ["npm"]' "$UPDATE_CALLS"
}
