#!/usr/bin/env bash

set -euo pipefail

repo_root=$(git rev-parse --show-toplevel)
cd "$repo_root"

pin_path=modules/features/agents/codex/_packages/codex-app/pin.json
appcast=$(jq -er '.appcast | select(startswith("https://"))' "$pin_path")
appcast_metadata=$(nix store prefetch-file --json "$appcast")
appcast_path=$(jq -er .storePath <<<"$appcast_metadata")

appcast_value() {
  xmlstarlet sel \
    -N sparkle=http://www.andymatuschak.org/xml-namespaces/sparkle \
    -t -v "$1" "$appcast_path"
}

enclosure='enclosure[contains(@url,"darwin-arm64")]'
item="//item[(not(sparkle:hardwareRequirements) or normalize-space(sparkle:hardwareRequirements)='arm64') and $enclosure][1]"
# xmlstarlet exits nonzero when the selected element is missing.
if ! version=$(appcast_value "$item/sparkle:shortVersionString") || [[ -z $version ]]; then
  version=$(appcast_value "$item/title")
fi
[[ ${#version} -le 128 && $version =~ ^[0-9]+(\.[0-9]+)+$ ]] || {
  printf 'codex-app: invalid appcast version\n' >&2
  exit 1
}
url_path="$item/$enclosure/@url"
url_count=$(appcast_value "count($url_path)")
[[ $url_count == 1 ]] || {
  printf 'codex-app: expected one darwin arm64 enclosure\n' >&2
  exit 1
}
url=$(appcast_value "$url_path")
expected_url="https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-${version}.zip"
[[ $url == "$expected_url" ]] || {
  printf 'codex-app: unexpected appcast download URL\n' >&2
  exit 1
}

archive_metadata=$(nix store prefetch-file --json "$url")
archive_path=$(jq -er .storePath <<<"$archive_metadata")
hash=$(jq -er .hash <<<"$archive_metadata")
# An empty rg result is a count mismatch. Keep unzip's status under pipefail.
plist_path=$(
  unzip -Z1 "$archive_path" |
    { rg '^[^/]+\.app/Contents/Info\.plist$' || [[ $? == 1 ]]; }
) || {
  status=$?
  printf 'codex-app: cannot list the app archive\n' >&2
  exit "$status"
}
[[ -n $plist_path && $plist_path != *$'\n'* ]] || {
  printf 'codex-app: expected one top-level app Info.plist\n' >&2
  exit 1
}

work_dir=$(mktemp -d "${TMPDIR:-/tmp}/codex-app-update.XXXXXX")
pin_tmp=$(mktemp "${pin_path}.tmp.XXXXXX")
trap 'rm -rf -- "$work_dir"; rm -f -- "$pin_tmp"' EXIT
unzip -p "$archive_path" "$plist_path" >"$work_dir/Info.plist"
plistutil -i "$work_dir/Info.plist" -o "$work_dir/Info.json" -f json

jq -e --slurpfile info "$work_dir/Info.json" --arg appName "${plist_path%%/*}" \
  --arg version "$version" --arg url "$url" --arg hash "$hash" '
  def verify($actual; $expected; $reason):
    if ($expected | type) == "string" and $actual == $expected then .
    else "codex-app: \($reason)\n" | halt_error(1) end;
  def display_name:
    if has("CFBundleDisplayName") and .CFBundleDisplayName != ""
    then .CFBundleDisplayName else .CFBundleName end;

  ($info[0] | objects // {}) as $bundle
  | verify($appName; .appName; "unexpected app bundle name")
  | verify($bundle.CFBundleIdentifier; .bundleIdentifier; "unexpected bundle identifier")
  | verify($bundle | display_name; .displayName; "unexpected bundle display name")
  | verify($bundle.CFBundleShortVersionString; $version; "bundle version does not match appcast")
  | .version = $version | .url = $url | .hash = $hash
' "$pin_path" >"$pin_tmp"
if ! cmp -s "$pin_tmp" "$pin_path"; then
  mv "$pin_tmp" "$pin_path"
fi
