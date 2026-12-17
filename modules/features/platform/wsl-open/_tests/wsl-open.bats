#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/platform/wsl-open/_packages/wsl-open/wsl-open.sh"
  export WSL_OPEN_REALPATH_BIN="$BATS_TEST_TMPDIR/realpath"
  export WSL_OPEN_WSLPATH_BIN="$BATS_TEST_TMPDIR/wslpath"
  export WSL_OPEN_HANDLER_BIN="$BATS_TEST_TMPDIR/rundll32.exe"
  export REALPATH_ARGS="$BATS_TEST_TMPDIR/realpath.args"
  export WSLPATH_ARGS="$BATS_TEST_TMPDIR/wslpath.args"
  export HANDLER_ARGS="$BATS_TEST_TMPDIR/handler.args"

  write_bash_stub "$WSL_OPEN_REALPATH_BIN" <<'STUB'
printf '%s\n' "$#" "$@" >"$REALPATH_ARGS"
printf '%s\n' "${REALPATH_OUTPUT:-/resolved/path}"
exit "${REALPATH_STATUS:-0}"
STUB
  write_bash_stub "$WSL_OPEN_WSLPATH_BIN" <<'STUB'
printf '%s\n' "$#" "$@" >"$WSLPATH_ARGS"
printf '%s\n' "${WSLPATH_OUTPUT:-C:\\resolved\\path}"
exit "${WSLPATH_STATUS:-0}"
STUB
  write_bash_stub "$WSL_OPEN_HANDLER_BIN" <<'STUB'
printf '%s\n' "$#" "$@" >"$HANDLER_ARGS"
exit "${HANDLER_STATUS:-0}"
STUB
}

run_wsl_open() {
  run env -u WSL_DISTRO_NAME -u WSL_INTEROP bash -eu -o pipefail "$SCRIPT" "$@"
}

@test "reports an unavailable Windows handler" {
  chmod -x "$WSL_OPEN_HANDLER_BIN"
  run_wsl_open https://example.com

  [ "$status" -eq 1 ]
  [ "$output" = "wsl-open: cannot execute Windows handler: $WSL_OPEN_HANDLER_BIN" ]
  [ ! -e "$HANDLER_ARGS" ]
}

@test "requires exactly one target" {
  run_wsl_open
  [ "$status" -eq 1 ]
  [[ "$output" == *"Usage: wsl-open URL_OR_PATH"* ]]

  run_wsl_open first second
  [ "$status" -eq 1 ]
  [[ "$output" == *"Usage: wsl-open URL_OR_PATH"* ]]
  [ ! -e "$HANDLER_ARGS" ]
}

@test "passes URLs and mailto through without WSL session variables or path conversion" {
  for url in 'https://example.com/login?state=a%20b&redirect_uri=http%3A%2F%2Flocalhost' mailto:user@example.com; do
    run_wsl_open "$url"
    [ "$status" -eq 0 ]
    [ "$(cat "$HANDLER_ARGS")" = "$(printf '%s\n' 2 url.dll,FileProtocolHandler "$url")" ]
  done
  [ ! -e "$REALPATH_ARGS" ]
  [ ! -e "$WSLPATH_ARGS" ]
}

@test "resolves and converts a local path as one argument" {
  local source_path="$BATS_TEST_TMPDIR/path with spaces"
  local resolved_path="/resolved/path with spaces"
  local windows_path="D:\\resolved\\path with spaces"

  REALPATH_OUTPUT="$resolved_path" \
    WSLPATH_OUTPUT="$windows_path" \
    run_wsl_open "$source_path"

  [ "$status" -eq 0 ]
  expected_realpath=$(printf '%s\n' 2 -- "$source_path")
  [ "$(cat "$REALPATH_ARGS")" = "$expected_realpath" ]
  expected_wslpath=$(printf '%s\n' 2 -w "$resolved_path")
  [ "$(cat "$WSLPATH_ARGS")" = "$expected_wslpath" ]
  expected_handler=$(printf '%s\n' 2 url.dll,FileProtocolHandler "$windows_path")
  [ "$(cat "$HANDLER_ARGS")" = "$expected_handler" ]
}

@test "propagates realpath wslpath and handler failures" {
  REALPATH_STATUS=21 run_wsl_open "$BATS_TEST_TMPDIR/file"
  [ "$status" -eq 21 ]
  [ ! -e "$WSLPATH_ARGS" ]
  [ ! -e "$HANDLER_ARGS" ]

  WSLPATH_STATUS=22 run_wsl_open "$BATS_TEST_TMPDIR/file"
  [ "$status" -eq 22 ]
  [ ! -e "$HANDLER_ARGS" ]

  HANDLER_STATUS=23 run_wsl_open https://example.com
  [ "$status" -eq 23 ]
}

@test "Nix package exposes wsl-open and x-www-browser as the same executable" {
  require_nix_fixture WSL_OPEN_TEST_PACKAGE "wsl-open package"

  [ "$(readlink -f "$WSL_OPEN_TEST_PACKAGE/bin/wsl-open")" = \
    "$(readlink -f "$WSL_OPEN_TEST_PACKAGE/bin/x-www-browser")" ]

  local target="$BATS_TEST_TMPDIR/package path"
  run env WSL_DISTRO_NAME=Ubuntu TEST_TMPDIR="$BATS_TEST_TMPDIR" \
    "$WSL_OPEN_TEST_PACKAGE/bin/wsl-open" "$target"

  [ "$status" -eq 0 ]
  expected_realpath=$(printf '%s\n' 2 -- "$target")
  [ "$(cat "$BATS_TEST_TMPDIR/package-realpath.args")" = "$expected_realpath" ]
  expected_wslpath=$(printf '%s\n' 2 -w "/package/resolved path")
  [ "$(cat "$BATS_TEST_TMPDIR/package-wslpath.args")" = "$expected_wslpath" ]
  expected_handler=$(printf '%s\n' 2 url.dll,FileProtocolHandler 'Z:\package\resolved path')
  [ "$(cat "$BATS_TEST_TMPDIR/package-handler.args")" = "$expected_handler" ]
}
