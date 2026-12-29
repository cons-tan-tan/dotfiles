#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture WINDOWS_COMPANION_DEPLOY_TEST_BIN "Windows companion deployment package"

  # On macOS the default temporary directory can be under the /var symlink.
  WORK=$(realpath -- "$BATS_TEST_TMPDIR")
  export WINDOWS_COMPANION_DEPLOY_ROOT_PREFIX="$WORK/Users"
  export WINDOWS_COMPANION_DEPLOY_RSYNC_STATE="$WORK/rsync-state"
  ROOT="$WINDOWS_COMPANION_DEPLOY_ROOT_PREFIX/test-user"
  SOURCE="$WORK/source"
  MANIFEST="$WORK/manifest.json"

  mkdir -p "$ROOT" "$SOURCE"
  unset WINDOWS_COMPANION_DEPLOY_MV_FAIL
  unset WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT
  unset WINDOWS_COMPANION_DEPLOY_RSYNC_SIGNAL_AFTER_AT
}

teardown() {
  # Bats also runs teardown when setup skipped before assigning fixture paths.
  chmod -R u+w -- "$BATS_TEST_TMPDIR"
}

write_manifest() {
  local files_json=${1:-'[]'}
  local trees_json=${2:-'[]'}
  jq -n \
    --arg root "$ROOT" \
    --argjson files "$files_json" \
    --argjson trees "$trees_json" \
    '{root: $root, directories: [".config/tool"], files: $files, trees: $trees}' \
    >"$MANIFEST"
}

assert_no_stages() {
  run find "$ROOT" -name '.deploy-file.*' -o -name '.*.new.*' -o -name '.*.backup.*'
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "deploys files and trees on the first run and replaces them on repeat" {
  printf 'first\n' >"$SOURCE/settings"
  mkdir -p "$SOURCE/tree"
  printf 'keep-v1\n' >"$SOURCE/tree/keep"
  printf 'remove-me\n' >"$SOURCE/tree/remove"
  files=$(jq -nc --arg source "$SOURCE/settings" \
    '[{source: $source, destination: ".config/tool/settings", mode: "0600"}]')
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: ".local/share/tool", excludes: []}]')
  write_manifest "$files" "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$ROOT/.config/tool/settings")" = first ]
  [ "$(stat -c '%a' "$ROOT/.config/tool/settings")" = 600 ]
  [ "$(cat "$ROOT/.local/share/tool/keep")" = keep-v1 ]

  printf 'second\n' >"$SOURCE/settings"
  printf 'keep-v2\n' >"$SOURCE/tree/keep"
  rm "$SOURCE/tree/remove"
  printf 'new\n' >"$SOURCE/tree/new"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$ROOT/.config/tool/settings")" = second ]
  [ "$(cat "$ROOT/.local/share/tool/keep")" = keep-v2 ]
  [ "$(cat "$ROOT/.local/share/tool/new")" = new ]
  [ ! -e "$ROOT/.local/share/tool/remove" ]
  assert_no_stages
}

@test "keeps quoted tree paths and exclusions separate across destinations" {
  mkdir -p "$SOURCE/one \"tree\"" "$SOURCE/two"
  printf 'plain\n' >"$SOURCE/file"
  printf 'first\n' >"$SOURCE/one \"tree\"/keep"
  printf 'excluded\n' >"$SOURCE/one \"tree\"/skip me"
  printf 'second\n' >"$SOURCE/two/skip me"
  files=$(jq -nc --arg source "$SOURCE/file" \
    '[{source: $source, destination: "root file"}]')
  trees=$(jq -nc --arg one "$SOURCE/one \"tree\"" --arg two "$SOURCE/two" \
    '[{source: $one, destination: "root tree", excludes: ["skip me"]},
      {source: $two, destination: "parent/second", excludes: []}]')
  write_manifest "$files" "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$ROOT/root file")" = plain ]
  [ "$(cat "$ROOT/root tree/keep")" = first ]
  [ ! -e "$ROOT/root tree/skip me" ]
  [ "$(cat "$ROOT/parent/second/skip me")" = second ]
  assert_no_stages

  printf 'stale\n' >"$ROOT/root tree/skip me"
  touch -r "$SOURCE/one \"tree\"" "$ROOT/root tree"
  # Visit the unchanged tree first so skipping it must still reach the stale file.
  write_manifest '[]' "$(jq -c reverse <<<"$trees")"
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ ! -e "$ROOT/root tree/skip me" ]
  [ "$(cat "$ROOT/root tree/keep")" = first ]
  [ "$(cat "$ROOT/parent/second/skip me")" = second ]
  assert_no_stages
}

@test "normalizes read-only source trees and skips unchanged DrvFS publications" {
  mkdir -p "$ROOT/.local/share/tool" "$SOURCE/tree"
  printf 'obsolete\n' >"$ROOT/.local/share/tool/obsolete"
  printf 'immutable\n' >"$SOURCE/immutable"
  ln -s ../immutable "$SOURCE/tree/keep"
  chmod -R a-w "$ROOT/.local/share/tool"
  chmod -R a-w "$SOURCE"
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: ".local/share/tool", excludes: []}]')
  write_manifest '[]' "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$ROOT/.local/share/tool/keep")" = immutable ]
  [ ! -e "$ROOT/.local/share/tool/obsolete" ]
  [ "$(stat -c '%a' "$ROOT/.local/share/tool")" = 755 ]
  [ "$(stat -c '%a' "$ROOT/.local/share/tool/keep")" = 644 ]
  assert_no_stages

  export WINDOWS_COMPANION_DEPLOY_RSYNC_STATE="$WORK/repeat-writes"
  export WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT=1
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ ! -e "$WINDOWS_COMPANION_DEPLOY_RSYNC_STATE" ]
  assert_no_stages
}

@test "repairs same-size edits despite matching mtimes" {
  local target="$ROOT/tool"
  mkdir -p "$SOURCE/tree" "$target"
  printf 'good\n' >"$SOURCE/tree/keep"
  printf 'edit\n' >"$target/keep"
  touch -r "$SOURCE/tree/keep" "$target/keep"
  touch -r "$SOURCE/tree" "$target"
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: "tool"}]')
  write_manifest '[]' "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$target/keep")" = good ]
  assert_no_stages
}

@test "keeps the existing tree and removes staging data when rsync fails" {
  mkdir -p "$ROOT/.local/share/tool"
  printf 'existing\n' >"$ROOT/.local/share/tool/keep"
  trees=$(jq -nc --arg source "$SOURCE/missing" \
    '[{source: $source, destination: ".local/share/tool", excludes: []}]')
  write_manifest '[]' "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 1 ]
  [ ! -e "$WINDOWS_COMPANION_DEPLOY_RSYNC_STATE" ]
  [ "$(cat "$ROOT/.local/share/tool/keep")" = existing ]
  assert_no_stages

  # A fresh destination reaches staging without a comparison.
  mv "$ROOT/.local/share/tool" "$ROOT/original"
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 1 ]
  [ "$(cat "$WINDOWS_COMPANION_DEPLOY_RSYNC_STATE")" = 1 ]
  [ ! -e "$ROOT/.local/share/tool" ]
  assert_no_stages
}

prepare_tree_publication() {
  mkdir -p "$ROOT/.local/share/tool/.~tmp~" "$SOURCE/tree/.~tmp~"
  printf 'existing\n' >"$ROOT/.local/share/tool/keep"
  printf 'original\n' >"$ROOT/.local/share/tool/.~tmp~/previous"
  ln -s keep "$ROOT/.local/share/tool/link"
  ln -s missing "$ROOT/.local/share/tool/dangling"
  chmod 400 "$ROOT/.local/share/tool/keep"
  chmod 500 "$ROOT/.local/share/tool"
  printf 'replacement\n' >"$SOURCE/tree/keep"
  printf 'new\n' >"$SOURCE/tree/.~tmp~/item"
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: ".local/share/tool", excludes: []}]')
  write_manifest '[]' "$trees"
}

assert_original_tree() {
  local tree=$1
  [ "$(cat "$tree/keep")" = existing ]
  [ "$(cat "$tree/.~tmp~/previous")" = original ]
  [ ! -e "$tree/.~tmp~/item" ]
  [ "$(readlink "$tree/link")" = keep ]
  [ "$(readlink "$tree/dangling")" = missing ]
  [ "$(stat -c '%a' "$tree/keep")" = 400 ]
  [ "$(stat -c '%a' "$tree")" = 500 ]
}

@test "publishes user files under rsync's .~tmp~ directory name" {
  prepare_tree_publication

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$ROOT/.local/share/tool/.~tmp~/item")" = new ]
  [ ! -e "$ROOT/.local/share/tool/.~tmp~/previous" ]
  assert_no_stages
}

@test "restores the existing tree when publication fails" {
  prepare_tree_publication
  export WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT=3

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 1 ]
  assert_original_tree "$ROOT/.local/share/tool"
  assert_no_stages
}

@test "a later failed publication removes only its own new tree" {
  mkdir -p "$ROOT/first" "$SOURCE/tree"
  printf 'new\n' >"$SOURCE/tree/keep"
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: "first"}, {source: $source, destination: "second"}]')
  write_manifest '[]' "$trees"

  # The first tree is staged, backed up and published. The new one needs no backup.
  export WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT=5
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [ "$(cat "$ROOT/first/keep")" = new ]
  [ ! -e "$ROOT/second" ]
  assert_no_stages
}

@test "restores the existing tree when interrupted immediately after publication" {
  prepare_tree_publication
  export WINDOWS_COMPANION_DEPLOY_RSYNC_SIGNAL_AFTER_AT=3

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 143 ]
  assert_original_tree "$ROOT/.local/share/tool"
  assert_no_stages
}

@test "keeps the original snapshot and reports its path when rollback fails" {
  prepare_tree_publication
  export WINDOWS_COMPANION_DEPLOY_RSYNC_SIGNAL_AFTER_AT=3
  export WINDOWS_COMPANION_DEPLOY_RSYNC_FAIL_AT=4

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 1 ]
  local message="windows-companion-deploy: rollback failed; recovery snapshot kept at "
  [[ "$output" == "$message$ROOT/.local/share/.tool.backup."*"/original" ]]
  assert_original_tree "${output#"$message"}"
}

@test "removes a staged file when install fails" {
  files=$(jq -nc --arg source "$SOURCE/missing" \
    '[{source: $source, destination: ".config/tool/settings", mode: "0644"}]')
  write_manifest "$files" '[]'

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [ ! -e "$ROOT/.config/tool/settings" ]
  assert_no_stages
}

@test "skips identical files and preserves the original when a required mv fails" {
  printf 'existing\n' >"$SOURCE/settings"
  files=$(jq -nc --arg source "$SOURCE/settings" \
    '[{source: $source, destination: "settings"}]')
  write_manifest "$files"
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]

  export WINDOWS_COMPANION_DEPLOY_MV_FAIL=1
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 0 ]
  assert_no_stages

  printf 'modified\n' >"$SOURCE/settings"
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 71 ]
  [ "$(cat "$ROOT/settings")" = existing ]
  assert_no_stages

  printf 'existing\n' >"$SOURCE/settings"
  chmod 600 "$ROOT/settings"
  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 71 ]
  [ "$(stat -c '%a' "$ROOT/settings")" = 600 ]
  assert_no_stages
}

@test "rejects roots outside the configured users directory" {
  ROOT="$WORK/outside/test-user"
  mkdir -p "$ROOT"
  write_manifest

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"must be one user below"* ]]
}

@test "fails when jq cannot enumerate manifest entries" {
  write_manifest '42'

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"Cannot iterate over number"* ]]
  assert_no_stages
}

@test "does not trim a Windows home to an existing directory" {
  ROOT+=$'\n'
  write_manifest

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -eq 1 ]
  [[ "$output" == *"unsafe or missing Windows home"* ]]
}

@test "rejects newlines in paths before they can change the destination" {
  printf 'contents\n' >"$SOURCE/file"
  for section in directories files trees; do
    jq -n --arg root "$ROOT" --arg section "$section" --arg source "$SOURCE" '
      {root: $root, directories: [], files: [], trees: []}
      | .[$section] = [
          if $section == "directories" then "unsafe\npath"
          elif $section == "files" then {source: ($source + "/file"), destination: "unsafe\npath"}
          else {source: $source, destination: "unsafe\n"}
          end
        ]' >"$MANIFEST"

    run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
    [ "$status" -eq 1 ]
    [[ "$output" == *"unsafe relative path"* ]]
    [ ! -e "$ROOT/unsafe" ]
    assert_no_stages
  done
}

@test "rejects traversal and symlink destination components" {
  printf 'contents\n' >"$SOURCE/file"
  files=$(jq -nc --arg source "$SOURCE/file" \
    '[{source: $source, destination: "../outside", mode: "0644"}]')
  write_manifest "$files" '[]'

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsafe relative path"* ]]

  mkdir -p "$WORK/outside"
  ln -s "$WORK/outside" "$ROOT/linked"
  files=$(jq -nc --arg source "$SOURCE/file" \
    '[{source: $source, destination: "first"},
      {source: $source, destination: "linked/settings"}]')
  write_manifest "$files" '[]'

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"traverses a symlink"* ]]
  [ ! -e "$ROOT/first" ]
  [ ! -e "$WORK/outside/settings" ]
}

@test "rejects tree destinations with a trailing slash" {
  mkdir -p "$SOURCE/tree"
  trees=$(jq -nc --arg source "$SOURCE/tree" \
    '[{source: $source, destination: "unsafe/", excludes: []}]')
  write_manifest '[]' "$trees"

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsafe relative path"* ]]
  assert_no_stages
}

@test "rejects a Windows home reached through a symlinked parent" {
  local actual_prefix="$WORK/actual/Users"
  local linked_prefix="$WINDOWS_COMPANION_DEPLOY_ROOT_PREFIX"
  mkdir -p "$actual_prefix/test-user"
  rm -rf "$linked_prefix"
  ln -s "$actual_prefix" "$linked_prefix"
  ROOT="$linked_prefix/test-user"
  write_manifest

  run "$WINDOWS_COMPANION_DEPLOY_TEST_BIN" "$MANIFEST"
  [ "$status" -ne 0 ]
  [[ "$output" == *"unsafe or missing Windows home"* ]]
}
