#!/usr/bin/env bash

set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

pins_path=.tack/pins.toml
node_dir=modules/features/agents/bee/_packages/bee/node

metadata=$(nix store prefetch-file --json https://registry.npmjs.org/@nulab/bee/latest)
metadata_path=$(jq -er .storePath <<<"$metadata")
version=$(jq -er '.version' "$metadata_path")
if [[ ${#version} -gt 128 || ! $version =~ ^[0-9]+(\.[0-9]+)+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]]; then
  printf 'bee: unsupported release version: %s\n' "$version" >&2
  exit 1
fi
old_url=$(yq -er '.inputs.bee-src.url | select(test("^github:nulab/bee/v.+$"))' "$pins_path")
new_url="github:nulab/bee/v${version}"

npm install --prefix "$node_dir" --package-lock-only --ignore-scripts \
  --no-audit --no-fund --save-exact "@nulab/bee@${version}"
if ! jq -es --arg version "$version" '
  length == 2 and
  .[0].dependencies["@nulab/bee"] == $version and
  .[1].packages[""].dependencies["@nulab/bee"] == $version and
  .[1].packages["node_modules/@nulab/bee"].version == $version
' "$node_dir/package.json" "$node_dir/package-lock.json" >/dev/null; then
  printf 'bee: npm did not pin @nulab/bee to %s\n' "$version" >&2
  exit 1
fi
if [[ $old_url != "$new_url" ]]; then
  URL=$new_url yq -i -o toml '.inputs.bee-src.url = strenv(URL)' "$pins_path"
fi
tack update bee-src
