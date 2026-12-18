#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/apps/host/_scripts/apply-winget.sh"
  WINDOWS_HOME="$BATS_TEST_TMPDIR/mnt/d/Users/O'Brien home"
  export WINGET_ARGS_FILE="$BATS_TEST_TMPDIR/winget.args"
  export WSLPATH_ARGS_FILE="$BATS_TEST_TMPDIR/wslpath.args"
  export WINDOWS_CONFIG_PATH="D:\\Users\\O'Brien home\\.config\\dev.winget"
}

create_windows_config() {
  mkdir -p "$WINDOWS_HOME/.config"
  : > "$WINDOWS_HOME/.config/dev.winget"
}

create_winget_stubs() {
  write_bash_stub "$BATS_TEST_TMPDIR/winget.exe" <<'STUB'
printf '%s\n' "$@" >"$WINGET_ARGS_FILE"
STUB
  write_bash_stub "$BATS_TEST_TMPDIR/wslpath" <<'STUB'
printf '%s\n' "$#" "$@" >"$WSLPATH_ARGS_FILE"
printf '%s\n' "$WINDOWS_CONFIG_PATH"
exit "${WSLPATH_STATUS:-0}"
STUB
}

run_apply_winget() {
  run env -u WSL_DISTRO_NAME -u WSL_INTEROP \
    PATH="$BATS_TEST_TMPDIR" \
    APPLY_WINGET_WINDOWS_HOMEDIR="$WINDOWS_HOME" \
    "$(command -v bash)" "$SCRIPT" "$@"
}

@test "fails when WinGet config has not been generated" {
  run_apply_winget

  [ "$status" -eq 1 ]
  [[ "$output" == *"Run 'nix run .#switch' first"* ]]
}

@test "fails when winget.exe is not in PATH" {
  create_windows_config

  run_apply_winget

  [ "$status" -eq 1 ]
  [[ "$output" == *"apply-winget: winget.exe not found"* ]]
}

@test "runs winget.exe without WSL session variables and preserves spaces in the path" {
  create_windows_config
  create_winget_stubs

  run_apply_winget --verbose "name with space"

  [ "$status" -eq 0 ]
  expected=$(printf '%s\n' \
    "configure" \
    "--accept-configuration-agreements" \
    "-f" \
    "$WINDOWS_CONFIG_PATH" \
    "--verbose" \
    "name with space")
  [ "$(cat "$WINGET_ARGS_FILE")" = "$expected" ]

  expected_wslpath=$(printf '%s\n' \
    "2" \
    "-w" \
    "$WINDOWS_HOME/.config/dev.winget")
  [ "$(cat "$WSLPATH_ARGS_FILE")" = "$expected_wslpath" ]
}

@test "does not invoke winget.exe when wslpath conversion fails" {
  create_windows_config
  create_winget_stubs

  WSLPATH_STATUS=23 run_apply_winget

  [ "$status" -eq 1 ]
  [[ "$output" == *"failed to convert"* ]]
  [ ! -e "$WINGET_ARGS_FILE" ]
}

@test "does not invoke winget.exe when wslpath returns an empty path" {
  create_windows_config
  create_winget_stubs

  WINDOWS_CONFIG_PATH= run_apply_winget

  [ "$status" -eq 1 ]
  [[ "$output" == *"returned an empty Windows path"* ]]
  [ ! -e "$WINGET_ARGS_FILE" ]
}

@test "Nix public app pins the Windows home and owner script" {
  [[ ${HOST_APP_KIND:-} != darwin ]] || skip "Linux only"
  require_nix_fixture APPLY_WINGET_PUBLIC_BIN "Linux apply-winget app"

  local public_script
  public_script="$(readlink -f "$APPLY_WINGET_PUBLIC_BIN")"
  grep -Fqx "export APPLY_WINGET_WINDOWS_HOMEDIR=$APPLY_WINGET_EXPECTED_WINDOWS_HOMEDIR" \
    "$public_script"
  grep -F 'exec "$WINGET_BIN" configure \' "$public_script"
  grep -F '  -f "$WIN_CONFIG_PATH" "$@"' "$public_script"
}
