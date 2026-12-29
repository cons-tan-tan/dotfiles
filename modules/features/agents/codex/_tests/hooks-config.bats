#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-${BATS_TEST_DIRNAME%/modules/features/*}}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture CODEX_CONFIG_RECONCILE_TEST_PACKAGE "Codex config reconciliation"
  require_nix_fixture CODEX_HOOK_STATE_TEST_GENERATOR "Codex hook state generation"
  require_nix_fixture CODEX_HOOK_STATE_TEST_PAYLOAD "prebuilt Codex merge payload"
  export TMPDIR="$BATS_TEST_TMPDIR/scratch"
  mkdir -p "$TMPDIR" "$BATS_TEST_TMPDIR/user home/.codex"
  TARGET="$BATS_TEST_TMPDIR/user home/.codex/config.toml"
}

assert_cleaned_up() {
  local leftovers
  shopt -s nullglob
  leftovers=("${TARGET}.hooks-"* "$TMPDIR"/codex-hooks-*)
  [ "${#leftovers[@]}" -eq 0 ]
}

run_reconcile() {
  run "$CODEX_CONFIG_RECONCILE_TEST_PACKAGE/bin/codex-config-reconcile" "$TARGET" "$@"
}

@test "hook inspection ignores inherited homes and the caller's project" {
  mkdir -p "$BATS_TEST_TMPDIR/caller/.codex" "$BATS_TEST_TMPDIR/project/.codex"
  printf 'invalid TOML' > "$BATS_TEST_TMPDIR/caller/.codex/config.toml"
  printf 'invalid TOML' > "$BATS_TEST_TMPDIR/project/.codex/config.toml"
  cd "$BATS_TEST_TMPDIR/project"
  run env HOME="$BATS_TEST_TMPDIR/caller" \
    CODEX_HOME="$BATS_TEST_TMPDIR/caller/.codex" \
    XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/caller/xdg" \
    "$CODEX_HOOK_STATE_TEST_GENERATOR/bin/codex-managed-hooks-state"

  [ "$status" -eq 0 ]
  jq -e '.hooks.state["/fixture/.codex/hooks.json:session_start:0:0"] ==
    {enabled: true, trusted_hash: "sha256:fixture"}' <<< "$output"
  [ "$(cat "$BATS_TEST_TMPDIR/caller/.codex/config.toml")" = 'invalid TOML' ]
  [ "$(cat "$BATS_TEST_TMPDIR/project/.codex/config.toml")" = 'invalid TOML' ]
  assert_cleaned_up
}

@test "runtime and prebuilt payloads preserve user settings and converge to identical config" {
  printf 'preserved = "user-owned"\n' > "$TARGET"
  chmod 640 "$TARGET"
  cp -p "$TARGET" "$BATS_TEST_TMPDIR/initial.toml"

  run_reconcile --state-generator "$CODEX_HOOK_STATE_TEST_GENERATOR/bin/codex-managed-hooks-state"
  [ "$status" -eq 0 ]
  [ "$(file_mode "$TARGET")" = 640 ]
  rg -F 'preserved = "user-owned"' "$TARGET"
  rg -F 'model = "managed"' "$TARGET"
  rg -F 'trusted_hash = "sha256:fixture"' "$TARGET"
  cp "$TARGET" "$BATS_TEST_TMPDIR/runtime.toml"

  mv "$BATS_TEST_TMPDIR/initial.toml" "$TARGET"
  for pass in 1 2; do
    if ((pass == 2)); then
      ln "$TARGET" "$BATS_TEST_TMPDIR/linked.toml"
    fi
    run_reconcile --payload "$CODEX_HOOK_STATE_TEST_PAYLOAD"
    [ "$status" -eq 0 ]
    cmp "$TARGET" "$BATS_TEST_TMPDIR/runtime.toml"
    [ "$(file_mode "$TARGET")" = 640 ]
  done
  [[ $TARGET -ef "$BATS_TEST_TMPDIR/linked.toml" ]]
  assert_cleaned_up
}

@test "an unchanged symlink is still replaced by a regular config" {
  local source="$BATS_TEST_TMPDIR/source.toml"
  run_reconcile --payload "$CODEX_HOOK_STATE_TEST_PAYLOAD"
  [ "$status" -eq 0 ]
  mv "$TARGET" "$source"
  ln -s "$source" "$TARGET"

  run_reconcile --payload "$CODEX_HOOK_STATE_TEST_PAYLOAD"
  [ "$status" -eq 0 ]
  [[ -f $TARGET && ! -L $TARGET ]]
  cmp "$source" "$TARGET"
  assert_cleaned_up
}

@test "first activation writes a private config" {
  run_reconcile --state-generator "$CODEX_HOOK_STATE_TEST_GENERATOR/bin/codex-managed-hooks-state"
  [ "$status" -eq 0 ]
  [ "$(file_mode "$TARGET")" = 600 ]
  rg -F 'trusted_hash = "sha256:fixture"' "$TARGET"
  assert_cleaned_up
}

assert_late_save_preserved() {
  CODEX_HOOKS_TEST_SAVE_TARGET="$TARGET" run_reconcile --payload "$1"
  [ "$status" -eq 1 ]
  [[ $output == *'codex-config-reconcile: config changed during reconciliation'* ]]
  [[ $output != *'saved during validation'* ]]
  printf 'preserved = "saved during validation"\n' | cmp - "$TARGET"
  assert_cleaned_up
}

@test "a runtime edit during schema validation survives reconciliation" {
  printf 'preserved = "initial"\n' > "$TARGET"
  assert_late_save_preserved "$CODEX_HOOK_STATE_TEST_PAYLOAD"
}

@test "a runtime edit matching the candidate is still reported during reconciliation" {
  local payload="$BATS_TEST_TMPDIR/payload.json"
  printf '{"preserved":"saved during validation"}\n' > "$payload"
  printf 'preserved = "initial"\n' > "$TARGET"
  run_reconcile --payload "$payload"
  [ "$status" -eq 0 ]
  mv "$TARGET" "$BATS_TEST_TMPDIR/candidate.toml"

  printf 'preserved = "initial"\n' > "$TARGET"
  assert_late_save_preserved "$payload"
  cmp "$BATS_TEST_TMPDIR/candidate.toml" "$TARGET"
}

@test "a runtime config created during schema validation survives first activation" {
  [ ! -e "$TARGET" ]
  assert_late_save_preserved "$CODEX_HOOK_STATE_TEST_PAYLOAD"
}

@test "hook inspection failure preserves the target and removes both temporary directories" {
  printf 'preserved = "before failure"\n' > "$TARGET"
  cp "$TARGET" "$BATS_TEST_TMPDIR/before.toml"
  CODEX_HOOKS_TEST_FAIL=1 run_reconcile --state-generator "$CODEX_HOOK_STATE_TEST_GENERATOR/bin/codex-managed-hooks-state"
  [ "$status" -eq 1 ]
  [[ $output == *'fixture hook inspection failure'* ]]
  cmp "$TARGET" "$BATS_TEST_TMPDIR/before.toml"
  assert_cleaned_up
}

@test "schema rejection leaves the original config intact" {
  printf 'preserved = 42\n' > "$TARGET"
  cp "$TARGET" "$BATS_TEST_TMPDIR/before.toml"
  run_reconcile --payload "$CODEX_HOOK_STATE_TEST_PAYLOAD"
  [ "$status" -ne 0 ]
  [[ $output == *'42 is not of type "string"'* ]]
  cmp "$TARGET" "$BATS_TEST_TMPDIR/before.toml"
  assert_cleaned_up
}
