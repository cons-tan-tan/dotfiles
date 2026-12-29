{ lib, pkgs }:
let
  alpha = pkgs.writeShellApplication {
    name = "update-alpha-test";
    text = ''
      printf 'alpha:%s\n' "$*" >>"''${UPDATE_PINS_TEST_LOG:?}"
      if [[ -n ''${UPDATE_PINS_TEST_REVISION:-} ]]; then
        history=$(git rev-list --all)
        tags=$(git tag --list)
        [[ $history == "$UPDATE_PINS_TEST_REVISION" && -z $tags ]]
      fi
      if [[ ''${UPDATE_PINS_TEST_TOUCH:-} == alpha ]]; then
        root=$(git rev-parse --show-toplevel)
        printf 'header\nchanged\nbaseline\n' >"$root/managed-pin"
      fi
      if [[ -n ''${UPDATE_PINS_TEST_SWITCH_REPO:-} ]]; then
        git -C "$UPDATE_PINS_TEST_SWITCH_REPO" switch --quiet -c other
      fi
    '';
  };
  beta = pkgs.writeShellApplication {
    name = "update-beta-test";
    text = ''
      printf 'beta:%s\n' "$@" >>"''${UPDATE_PINS_TEST_LOG:?}"
      if [[ ''${UPDATE_PINS_TEST_FAIL:-} == beta ]]; then
        exit 42
      fi
    '';
  };
  runner =
    (import ../_interface/app-set.nix {
      inherit pkgs;
      updateScripts = {
        alpha = {
          command = [
            (lib.getExe alpha)
            "fixed"
          ];
          description = "Update alpha fixture";
        };
        beta = {
          command = [
            (lib.getExe beta)
            "two words"
            ""
            "two\nlines"
          ];
          description = "Update beta fixture";
        };
      };
    }).validationsByName.update-pins;
in
{
  name = "update-pins-runner";
  testFiles = [ "modules/features/update-pins/_tests/update-pins.bats" ];
  sourceFiles = [ "modules/features/checks/_interface/bats/test-helper.bash" ];
  nativeBuildInputs = [ pkgs.git ];
  environment.UPDATE_PINS_TEST_BIN = lib.getExe runner;
}
