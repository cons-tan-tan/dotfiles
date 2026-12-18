#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture CODEX_UPDATE_TEST_BIN 'Packaged Codex app updater'
}

@test "Codex app updater validates the archive and accepts CFBundleName fallback" {
  local repo="$BATS_TEST_TMPDIR/repo"
  local fixture="$BATS_TEST_TMPDIR/fixture"
  local appcast="$fixture/appcast.xml"
  local archive="$fixture/Codex.zip"
  local pin=modules/features/agents/codex/_packages/codex-app/pin.json
  local url=https://persistent.oaistatic.com/codex-app-prod/ChatGPT-darwin-arm64-2.0.0.zip
  mkdir -p "$repo/$(dirname "$pin")" "$fixture/ChatGPT.app/Contents"
  git -C "$repo" init --quiet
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
  printf '%s\n' \
    '<?xml version="1.0" encoding="UTF-8"?>' \
    '<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel><item>' \
    '<sparkle:shortVersionString>2.0.0</sparkle:shortVersionString>' \
    "<enclosure url=\"${url}\"/>" \
    '</item></channel></rss>' >"$appcast"
  printf '%s\n' \
    '<?xml version="1.0" encoding="UTF-8"?>' \
    '<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">' \
    '<plist version="1.0"><dict>' \
    '<key>CFBundleIdentifier</key><string>com.openai.codex</string>' \
    '<key>CFBundleName</key><string>ChatGPT</string>' \
    '<key>CFBundleShortVersionString</key><string>2.0.0</string>' \
    '</dict></plist>' >"$fixture/ChatGPT.app/Contents/Info.plist"
  (cd "$fixture" && zip -qr "$archive" ChatGPT.app)

  cd "$repo"
  run env PATH= UPDATE_APPCAST="$appcast" UPDATE_ARCHIVE="$archive" "$CODEX_UPDATE_TEST_BIN"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ "$(jq -r .version "$repo/$pin")" = 2.0.0 ]
  [ "$(jq -r .url "$repo/$pin")" = "$url" ]
  [ "$(jq -r .hash "$repo/$pin")" = sha256-new ]
}
