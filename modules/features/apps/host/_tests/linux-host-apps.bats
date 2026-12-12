#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  SCRIPT="$DOTFILES_TEST_REPO_ROOT/modules/features/apps/host/_scripts/linux-host.sh"
  export PATH="$BATS_TEST_TMPDIR:$PATH"
  export WSL_RUNTIME_DIR="$BATS_TEST_TMPDIR/WSL"
  export NIXOS_MARKER_PATH="$BATS_TEST_TMPDIR/NIXOS"
  export NH_CLEANUP_SYSTEMD_INSTALLER="$BATS_TEST_TMPDIR/install timers"
  export HM_TARGET_WSL=alice@wsl-aarch64 HM_TARGET_LINUX=alice@linux-aarch64
  export NIXOS_TARGET=wsl-aarch64
  unset WSL_DISTRO_NAME

  write_bash_stub "$BATS_TEST_TMPDIR/nh" <<'STUB'
printf '%s\n' nh "$@"
exit "${NH_STUB_STATUS:-0}"
STUB
  write_bash_stub "$BATS_TEST_TMPDIR/sudo" <<'STUB'
printf '%s\n' sudo "$@"
exit "${INSTALL_STATUS:-0}"
STUB
}

@test "NixOS-WSL builds and switches through nh without outer sudo" {
  export WSL_DISTRO_NAME=NixOS
  touch "$NIXOS_MARKER_PATH"

  for action in build switch; do
    run env HOST_ACTION="$action" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' nh os "$action" '.#wsl-aarch64')" ]
  done
}

@test "WSL runtime marker selects the system even without WSL_DISTRO_NAME" {
  mkdir "$WSL_RUNTIME_DIR"
  touch "$NIXOS_MARKER_PATH"

  run env HOST_ACTION=build bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' nh os build '.#wsl-aarch64')" ]
}

@test "a NixOS marker alone keeps standalone Linux Home Manager" {
  touch "$NIXOS_MARKER_PATH"

  for action in build switch; do
    run env HOST_ACTION="$action" bash "$SCRIPT"
    [ "$status" -eq 0 ]
    [ "$output" = "$(printf '%s\n' nh home "$action" '.#alice@linux-aarch64')" ]
  done
}

@test "Ubuntu WSL build passes arguments to nh without installing timers" {
  run env WSL_DISTRO_NAME=Ubuntu HOST_ACTION=build bash "$SCRIPT" --out-link "my result"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' nh home build '.#alice@wsl-aarch64' --out-link 'my result')" ]
}

@test "Ubuntu WSL bootstrap installs timers before the Home Manager switch" {
  run env WSL_DISTRO_NAME=Ubuntu HOST_ACTION=switch bash "$SCRIPT"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' 'Installing system-level Nix cleanup timer' \
    sudo "$NH_CLEANUP_SYSTEMD_INSTALLER" nh home switch '.#alice@wsl-aarch64')" ]
}

@test "Ubuntu WSL stops before nh if the timer installation fails" {
  run env WSL_DISTRO_NAME=Ubuntu HOST_ACTION=switch INSTALL_STATUS=49 bash "$SCRIPT"
  [ "$status" -eq 49 ]
  [ "$output" = "$(printf '%s\n' 'Installing system-level Nix cleanup timer' \
    sudo "$NH_CLEANUP_SYSTEMD_INSTALLER")" ]
}

@test "Ubuntu WSL switch --dry leaves system timers alone" {
  run env WSL_DISTRO_NAME=Ubuntu HOST_ACTION=switch bash "$SCRIPT" --dry
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' nh home switch '.#alice@wsl-aarch64' --dry)" ]
}

@test "Linux apps return the nh exit status" {
  run env NH_STUB_STATUS=42 HOST_ACTION=build bash "$SCRIPT"
  [ "$status" -eq 42 ]
  [ "$output" = "$(printf '%s\n' nh home build '.#alice@linux-aarch64')" ]
}

@test "a missing target fails before invoking nh or installing timers" {
  unset HM_TARGET_WSL
  run env WSL_DISTRO_NAME=Ubuntu HOST_ACTION=switch bash "$SCRIPT"
  [ "$status" -ne 0 ]
  [[ "$output" == *HM_TARGET_WSL* ]]
  [[ "$output" != *$'sudo\n'* && "$output" != *$'nh\n'* ]]

  touch "$NIXOS_MARKER_PATH"
  unset NIXOS_TARGET
  run env WSL_DISTRO_NAME=NixOS HOST_ACTION=build bash "$SCRIPT"
  [ "$status" -ne 0 ]
  [[ "$output" == *NIXOS_TARGET* ]]
  [[ "$output" != *$'nh\n'* ]]
}
