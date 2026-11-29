#!/usr/bin/env bash

set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

pins_path=.tack/pins.toml
pin_path=modules/features/agents/difit/_packages/difit/pin.json
package_set=modules/features/nixpkgs/_interface/nix-update-package-set.nix

metadata=$(nix store prefetch-file --json https://registry.npmjs.org/difit/latest)
metadata_path=$(jq -er .storePath <<<"$metadata")
version=$(jq -er '.version' "$metadata_path")
if [[ ${#version} -gt 128 || ! $version =~ ^[0-9]+(\.[0-9]+)+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]]; then
  printf 'difit: unsupported release version: %s\n' "$version" >&2
  exit 1
fi
old_url=$(yq -er '.inputs.difit-src.url | select(test("^github:yoshiko-pg/difit/v.+$"))' "$pins_path")
new_url="github:yoshiko-pg/difit/v${version}"
if [[ $old_url != "$new_url" ]]; then
  URL=$new_url yq -i -o toml '.inputs.difit-src.url = strenv(URL)' "$pins_path"
fi
tack update difit-src
nix-update \
  --file "$package_set" \
  --version skip \
  --override-filename "$pin_path" \
  difit
