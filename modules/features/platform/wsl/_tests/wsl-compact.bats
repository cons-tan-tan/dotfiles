#!/usr/bin/env bats

setup() {
  local repo_root=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
  wrapper="$repo_root/modules/features/platform/wsl/_scripts/wsl-compact.sh"
  export script='/mnt/c/User Files/Compact-WslDisk.ps1'
  export WSL_DISTRO_NAME=DifferentDistro
  export root_path='\\wsl.localhost\Nix OS\'
  export windows_path='C:\User Files\Compact-WslDisk.ps1'
  cat >"$BATS_TEST_TMPDIR/wslpath" <<'STUB'
#!/bin/sh
case "$2" in
/) printf '%s\n' "$root_path" ;;
"$script") printf '%s\n' "$windows_path" ;;
*) exit 1 ;;
esac
STUB
  cat >"$BATS_TEST_TMPDIR/pwsh.exe" <<'STUB'
#!/bin/sh
printf '<%s>\n' "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/wslpath" "$BATS_TEST_TMPDIR/pwsh.exe"
  export PATH="$BATS_TEST_TMPDIR:$PATH"
}

@test "defaults to previewing the distribution owning the root" {
  run bash -eu "$wrapper"
  [ "$status" -eq 0 ]
  [ "${lines[3]}" = "<$windows_path>" ]
  [ "${lines[5]}" = '<Nix OS>' ]
  [ "${lines[7]}" = '<Preview>' ]
}

@test "explicit apply hands off to Windows and supports the legacy WSL share name" {
  root_path='\\wsl$\NixOS\'
  run bash -eu "$wrapper" --apply
  [ "$status" -eq 0 ]
  [ "${lines[5]}" = '<NixOS>' ]
  [ "${lines[7]}" = '<Launch>' ]
}

@test "refuses an unknown switch or a root outside a WSL share" {
  run bash -eu "$wrapper" --apply extra
  [ "$status" -eq 2 ]
  root_path='C:\'
  run bash -eu "$wrapper" --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *'could not identify'* ]]
}
