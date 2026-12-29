{ pkgs }:
let
  tools = import ../../_tests/paired-source-tools.nix {
    inherit pkgs;
    npmPackage = "@nulab/bee";
  };
  updater = pkgs.callPackage ../_scripts/update.nix {
    inherit (tools) nix tack;
    nodejs_24 = pkgs.writeShellApplication {
      name = "npm";
      runtimeInputs = [
        pkgs.coreutils
        pkgs.jq
      ];
      text = builtins.readFile ./npm.sh;
    };
  };
in
{
  group = "shellWrappers";
  nativeBuildInputs = with pkgs; [
    coreutils
    gitMinimal
    jq
    yq-go
  ];
  environment.BEE_UPDATE_TEST_BIN = pkgs.lib.getExe updater;
  testFiles = [ "modules/features/agents/bee/_tests/update-script.bats" ];
}
