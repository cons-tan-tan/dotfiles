#!/usr/bin/env bash

set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

package_dir=modules/features/agents/base/_packages/shellfirm
pin_path="$package_dir/pin.json"
package_lock="$package_dir/Cargo.lock"
guard_manifest=modules/features/agents/base/_packages/command-guard/Cargo.toml
package_set=modules/features/nixpkgs/_interface/nix-update-package-set.nix

tag=$(gh-api-get repos/kaplanelad/shellfirm/releases/latest | jq -er '.tag_name')
version=${tag#v}
if [[ $tag != v"$version" || ${#version} -gt 128 || ! $version =~ ^[0-9]+(\.[0-9]+)+(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$ ]]; then
  printf 'shellfirm: unsupported release tag: %s\n' "$tag" >&2
  exit 1
fi
source_url="https://github.com/kaplanelad/shellfirm/archive/refs/tags/v${version}.tar.gz"
source_metadata=$(nix store prefetch-file --unpack --json "$source_url")
source_path=$(jq -er .storePath <<<"$source_metadata")
work_dir=$(mktemp -d "${TMPDIR:-/tmp}/shellfirm-update.XXXXXX")
trap 'rm -rf -- "$work_dir"' EXIT
cp -R "$source_path" "$work_dir/source"
chmod -R u+w "$work_dir/source"
patch --directory="$work_dir/source" --strip=1 --input="$repo_root/$package_dir/ratatui-0.30.patch"
cp "$package_lock" "$work_dir/source/Cargo.lock"
source_manifest="$work_dir/source/Cargo.toml"
cargo update --manifest-path "$source_manifest"
if ! cargo metadata --locked --offline --no-deps --format-version 1 --manifest-path "$source_manifest" |
  jq -e --arg version "$version" '
    [.packages[] | select(.name == "shellfirm" and .source == null) | .version] == [$version]
  ' >/dev/null; then
  printf 'shellfirm: expected one local shellfirm package at version %s\n' "$version" >&2
  exit 1
fi
cp "$work_dir/source/Cargo.lock" "$package_lock"

# nix-update builds the candidate package, so its repository-owned lockfile
# must already match the candidate release before that build starts.
nix-update \
  --file "$package_set" \
  --version "$version" \
  --override-filename "$pin_path" \
  shellfirm

[[ $(rg -c '^shellfirm = \{ version = "=[^"]+", default-features = false \}$' "$guard_manifest") == 1 ]] || {
  printf 'shellfirm: expected one exact command-guard dependency\n' >&2
  exit 1
}
SHELLFIRM_VERSION=$version perl -0pi -e '
  s{^(shellfirm = \{ version = ")=[^"]+(".*)$}{$1=$ENV{SHELLFIRM_VERSION}$2}m
' "$guard_manifest"
cargo update \
  --manifest-path "$guard_manifest" \
  --package shellfirm \
  --precise "$version"
