#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture HOST_APP_KIND "packaged host apps"

  cd "$BATS_TEST_TMPDIR"
  touch flake.nix
  export PATH="$PWD:$PATH"
  export WSL_RUNTIME_DIR="$PWD/WSL" NIXOS_MARKER_PATH="$PWD/NIXOS"
  unset WSL_DISTRO_NAME

  # Exercise the app's own nh even if the login session selects another checkout.
  export NH_OS_FLAKE=./other NH_HOME_FLAKE=./other NH_DARWIN_FLAKE=./other
  export NH_NO_CHECKS=1 NH_ROM=0
  write_bash_stub "$PWD/nh" <<'STUB'
echo "unexpected nh from PATH" >&2
exit 72
STUB
  # Stop at the Nix process boundary before any build or activation.
  write_bash_stub "$PWD/nix" <<'STUB'
printf '%s\n' "$@" > nix.args
exit 73
STUB
  write_bash_stub "$PWD/sudo" <<'STUB'
printf '%s\n' "$@" > sudo.args
exit 74
STUB
}

assert_host_apps() {
  local platform=$1 target=$2 app action
  for action in build switch; do
    if [[ $action == build ]]; then
      app=$HOST_BUILD_PUBLIC_BIN
    else
      app=$HOST_SWITCH_PUBLIC_BIN
    fi

    run "$app" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"nh $platform $action "* ]]

    : > nix.args
    run "$app" --dry
    [ "$status" -ne 0 ]
    [ "$(head -n 1 nix.args)" = build ]
    grep -Fx ".#$target" nix.args
    [ ! -e sudo.args ]
  done
}

@test "public Darwin apps resolve the local Darwin system through nh" {
  [[ $HOST_APP_KIND == darwin ]] || skip "Darwin only"
  assert_host_apps darwin darwinConfigurations.constantan.config.system.build.toplevel
}

@test "public NixOS-WSL apps resolve the local system through nh" {
  [[ $HOST_APP_KIND == linux-host ]] || skip "Linux only"
  export WSL_DISTRO_NAME=NixOS
  touch "$NIXOS_MARKER_PATH"
  assert_host_apps os "nixosConfigurations.$HOST_EXPECTED_NIXOS_WSL.config.system.build.toplevel"
}

@test "public Linux apps resolve the local standalone home through nh" {
  [[ $HOST_APP_KIND == linux-host ]] || skip "Linux only"
  assert_host_apps home "homeConfigurations.$HOST_EXPECTED_HM_LINUX.config.home.activationPackage"
}

@test "public Ubuntu WSL apps use the local home and pin the bootstrap installer" {
  [[ $HOST_APP_KIND == linux-host ]] || skip "Linux only"
  export WSL_DISTRO_NAME=Ubuntu
  assert_host_apps home "homeConfigurations.$HOST_EXPECTED_HM_WSL.config.home.activationPackage"

  run "$HOST_SWITCH_PUBLIC_BIN"
  [ "$status" -eq 74 ]
  installer=$(cat sudo.args)
  [[ $installer == /nix/store/*/bin/install-nh-cleanup-systemd ]]
  [ -x "$installer" ]
}
