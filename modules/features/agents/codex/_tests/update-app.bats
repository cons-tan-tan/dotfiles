#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture CODEX_UPDATE_TEST_BIN 'Packaged Codex app updater'
  local repo="$BATS_TEST_TMPDIR/repo"
  fixture="$BATS_TEST_TMPDIR/fixture"
  appcast="$fixture/appcast.xml"
  archive="$fixture/Codex.zip"
  pin=modules/features/agents/codex/_packages/codex-app/pin.json
  url=https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-2.0.0.zip
  mkdir -p "$repo/$(dirname "$pin")" "$fixture/ChatGPT.app/Contents"
  init_test_repo "$repo"
  jq -n '
    {
      version: "1.0.0",
      appcast: "https://example.invalid/appcast.xml",
      url: "https://example.invalid/old.zip",
      hash: "sha256-old",
      appName: "ChatGPT.app",
      bundleIdentifier: "com.openai.codex",
      displayName: "ChatGPT"
    }
  ' >"$repo/$pin"
  bundle_identifier=com.openai.codex
  bundle_version=2.0.0
  write_archive
  cd "$repo" || return 1
}

write_archive() {
  printf '%s\n' \
    '<?xml version="1.0" encoding="UTF-8"?>' \
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
    '<plist version="1.0"><dict>' \
    "<key>CFBundleIdentifier</key><string>$bundle_identifier</string>" \
    '<key>CFBundleName</key><string>ChatGPT</string>' \
    "$@" \
    "<key>CFBundleShortVersionString</key><string>$bundle_version</string>" \
    '</dict></plist>' >"$fixture/ChatGPT.app/Contents/Info.plist"
  (cd "$fixture" && zip -qr "$archive" ChatGPT.app)
}

run_updater() {
  printf '%s\n' \
    '<?xml version="1.0" encoding="UTF-8"?>' \
    '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>' \
    "$@" \
    '</channel></rss>' >"$appcast"
  run env PATH= UPDATE_APPCAST="$appcast" UPDATE_ARCHIVE="$archive" "$CODEX_UPDATE_TEST_BIN"
}

assert_archive_rejected() {
  cp "$pin" "$BATS_TEST_TMPDIR/original.json"
  run_updater "<item><title>2.0.0</title><enclosure url=\"$url\"/></item>"
  [ "$status" -eq "$1" ]
  [[ "$output" == *"$2"* ]]
  cmp "$BATS_TEST_TMPDIR/original.json" "$pin"
}

@test "Codex app updater selects the arm64 item and accepts CFBundleName fallback" {
  run_updater \
    '<item><sparkle:hardwareRequirements>x86_64</sparkle:hardwareRequirements>' \
    '<sparkle:shortVersionString>3.0.0</sparkle:shortVersionString>' \
    "<enclosure url=\"$url\"/></item>" \
    '<item><sparkle:shortVersionString>2.0.0</sparkle:shortVersionString>' \
    '<enclosure url="https://example.invalid/darwin-x64.zip"/>' \
    "<enclosure url=\"$url\"/></item>"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(jq -r .version "$pin")" = 2.0.0 ]
  [ "$(jq -r .url "$pin")" = "$url" ]
  [ "$(jq -r .hash "$pin")" = sha256-new ]
}

@test "Codex app updater rejects ambiguous arm64 enclosures before changing the pin" {
  local original
  original=$(<"$pin")
  run_updater \
    '<item><sparkle:shortVersionString>2.0.0</sparkle:shortVersionString>' \
    "<enclosure url=\"$url\"/><enclosure url=\"$url\"/></item>"
  [ "$status" -eq 1 ]
  [[ "$output" == *"expected one darwin arm64 enclosure"* ]]
  [ "$(<"$pin")" = "$original" ]
}

@test "Codex app updater rejects a failed ZIP listing even after receiving the plist path" {
  export CODEX_TEST_FAIL_ZIP_LISTING=1
  assert_archive_rejected 9 "codex-app: cannot list the app archive"
}

@test "Codex app updater rejects a ZIP without a top-level app plist" {
  zip -qd "$archive" ChatGPT.app/Contents/Info.plist
  assert_archive_rejected 1 "codex-app: expected one top-level app Info.plist"
}

@test "Codex app updater rejects a ZIP with two top-level app plists" {
  (
    cd "$fixture" || exit 1
    cp -R ChatGPT.app Another.app
    zip -qr "$archive" Another.app
  )
  assert_archive_rejected 1 "codex-app: expected one top-level app Info.plist"
}

@test "Codex app updater rejects a valid bundle with an unexpected app filename" {
  jq '.appName = "Another.app"' "$pin" >"$pin.tmp"
  mv "$pin.tmp" "$pin"
  assert_archive_rejected 1 "codex-app: unexpected app bundle name"
}

@test "Codex app updater uses CFBundleName for an empty display name" {
  write_archive '<key>CFBundleDisplayName</key><string/>'
  run_updater "<item><title>2.0.0</title><enclosure url=\"$url\"/></item>"
  [ "$status" -eq 0 ]
  [ "$(jq -r .version "$pin")" = 2.0.0 ]
}

@test "Codex app updater rejects a boolean display name despite a valid CFBundleName" {
  write_archive '<key>CFBundleDisplayName</key><false/>'
  assert_archive_rejected 1 "codex-app: unexpected bundle display name"
}

@test "Codex app updater rejects a trailing newline in the bundle identifier" {
  bundle_identifier+=$'\n'
  write_archive
  assert_archive_rejected 1 "codex-app: unexpected bundle identifier"
}

@test "Codex app updater rejects a trailing newline in the bundle version" {
  bundle_version+=$'\n'
  write_archive
  assert_archive_rejected 1 "codex-app: bundle version does not match appcast"
}

@test "Codex app updater uses the title when the short version is missing" {
  run_updater \
    '<item><title>2.0.0</title>' \
    "<enclosure url=\"$url\"/></item>"
  [ "$status" -eq 0 ]
  [ "$(jq -r .version "$pin")" = 2.0.0 ]
}

@test "Codex app updater rejects a malformed short version even with a valid title" {
  local original
  original=$(<"$pin")
  run_updater \
    '<item><title>2.0.0</title><sparkle:shortVersionString>invalid</sparkle:shortVersionString>' \
    "<enclosure url=\"$url\"/></item>"
  [ "$status" -eq 1 ]
  [[ "$output" == *"invalid appcast version"* ]]
  [ "$(<"$pin")" = "$original" ]
}
