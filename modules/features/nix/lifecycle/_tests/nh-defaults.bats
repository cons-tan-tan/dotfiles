#!/usr/bin/env bats

DOTFILES_TEST_REPO_ROOT=${DOTFILES_TEST_REPO_ROOT:-$(git -C "$BATS_TEST_DIRNAME" rev-parse --show-toplevel)}
source "$DOTFILES_TEST_REPO_ROOT/modules/features/checks/_interface/bats/test-helper.bash"

setup() {
  require_nix_fixture NH_DEFAULTS_BIN "configured nh"
  cd "$BATS_TEST_TMPDIR"
  touch flake.nix
  unset NH_FLAKE NH_OS_FLAKE NH_HOME_FLAKE NH_DARWIN_FLAKE
  export PATH="$PWD:$PATH" NH_NO_CHECKS=1 NH_ROM=0
  write_bash_stub "$PWD/nix" <<'STUB'
printf '%s\n' "$@" > nix.args
exit 73
STUB
}

assert_nh_target() {
  local platform=$1 expected=$2
  shift 2
  : > nix.args
  run "$NH_DEFAULTS_BIN" "$platform" switch --dry "$@"
  [ "$status" -ne 0 ]
  [ "$(head -n 1 nix.args)" = build ]
  grep -Fx ".#$expected" nix.args
}

@test "nh resolves the host without login session variables" {
  if [[ $(uname -s) == Darwin ]]; then
    assert_nh_target darwin darwinConfigurations.mac.config.system.build.toplevel
  else
    assert_nh_target os nixosConfigurations.wsl.config.system.build.toplevel
  fi
}

@test "nh respects explicit environment and CLI targets over the installed default" {
  assert_nh_target home homeConfigurations.user@linux.config.home.activationPackage
  export NH_HOME_FLAKE=.#other
  assert_nh_target home homeConfigurations.other.config.home.activationPackage
  assert_nh_target home homeConfigurations.local.config.home.activationPackage .#local
}
