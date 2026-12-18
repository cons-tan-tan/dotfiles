#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture WATCHEXEC_UPDATE_TEST_FIXTURE 'watchexec updater dependencies'
  local repo="$BATS_TEST_TMPDIR/repo"
  local stubs="$BATS_TEST_TMPDIR/stubs"
  export UPDATE_RELEASE_JSON="$BATS_TEST_TMPDIR/release.json"
  pin=modules/features/development/watchexec/_overlays/pin.json
  local target=aarch64-apple-darwin
  local asset=watchexec-2.0.0-${target}.tar.xz
  mkdir -p "$repo/$(dirname "$pin")" "$stubs"
  cd "$repo"
  git init --quiet
  jq -n --arg target "$target" '
    {version: "1.0.0", assets: {"aarch64-darwin": {target: $target, hash: "sha256-old"}}}
  ' >"$pin"
  jq -n \
    --arg name "$asset" \
    --arg url "https://github.com/watchexec/watchexec/releases/download/v2.0.0/${asset}" '
    {tag_name: "v2.0.0", assets: [{name: $name, state: "uploaded", browser_download_url: $url}]}
  ' >"$UPDATE_RELEASE_JSON"

  write_bash_stub "$stubs/gh-api-get" <<'SH'
cat "$UPDATE_RELEASE_JSON"
SH
  write_bash_stub "$stubs/nix" <<'SH'
printf '{"hash":"sha256-new"}\n'
SH

  export PATH="$stubs:$PATH"
}

run_update() {
  run bash "$DOTFILES_TEST_REPO_ROOT/modules/features/development/watchexec/_scripts/update.sh"
}

@test "watchexec updater derives asset names from the release version" {
  run_update
  [ "$status" -eq 0 ]
  jq -e '.version == "2.0.0" and .assets["aarch64-darwin"].hash == "sha256-new"' "$pin"
}

assert_invalid_pin_preserved() {
  jq "$1" "$pin" >original.json
  cp original.json "$pin"

  run_update

  [ "$status" -ne 0 ]
  cmp original.json "$pin"
}

@test "watchexec updater rejects an empty asset map without publishing a new version" {
  assert_invalid_pin_preserved '.assets = {}'
}

@test "watchexec updater discards partial results if an asset cannot be decoded" {
  assert_invalid_pin_preserved '.assets.bad = {target: [], hash: "sha256-old"}'
}
