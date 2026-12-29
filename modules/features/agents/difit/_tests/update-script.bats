#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture DIFIT_UPDATE_TEST_BIN 'Packaged difit updater'
}

@test "difit updater advances its paired input before delegating hashes to nix-update" {
  local repo="$BATS_TEST_TMPDIR/repo"
  local metadata="$BATS_TEST_TMPDIR/metadata.json"
  local calls="$BATS_TEST_TMPDIR/calls"
  local pins=.tack/pins.toml
  local pin=modules/features/agents/difit/_packages/difit/pin.json
  init_test_repo "$repo"
  cd "$repo" || return 1
  mkdir -p .tack "$(dirname "$pin")"
  cat >"$pins" <<'TOML'
[inputs.difit-src]
url = "github:yoshiko-pg/difit/v1.0.0"

[inputs.other]
url = "github:yoshiko-pg/difit/v1.0.0"
TOML
  printf '{}\n' >"$pin"
  jq -n '{version: "2.0.0"}' >"$metadata"

  run env PATH= UPDATE_CALLS="$calls" UPDATE_METADATA="$metadata" "$DIFIT_UPDATE_TEST_BIN"
  [ "$status" -eq 0 ]
  [ "$(yq -r '.inputs.difit-src.url' "$pins")" = github:yoshiko-pg/difit/v2.0.0 ]
  [ "$(yq -r '.inputs.other.url' "$pins")" = github:yoshiko-pg/difit/v1.0.0 ]
  jq -es --arg pin "$pin" '
    . == [
      ["tack", "update", "difit-src", "github:yoshiko-pg/difit/v2.0.0"],
      ["nix-update", "--file", "modules/features/nixpkgs/_interface/nix-update-package-set.nix",
       "--version", "skip", "--override-filename", $pin, "difit"]
    ]
  ' "$calls"
}
