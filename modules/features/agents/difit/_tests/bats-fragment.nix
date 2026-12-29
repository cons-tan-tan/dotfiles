{ pkgs }:
let
  tools = import ../../_tests/paired-source-tools.nix {
    inherit pkgs;
    npmPackage = "difit";
  };
  updater = pkgs.callPackage ../_scripts/update.nix {
    inherit (tools) nix tack;
    nix-update = pkgs.writeShellApplication {
      name = "nix-update";
      runtimeInputs = [ pkgs.jq ];
      text = ''
        jq -cn --args '$ARGS.positional' -- nix-update "$@" >>"$UPDATE_CALLS"
      '';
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
  environment.DIFIT_UPDATE_TEST_BIN = pkgs.lib.getExe updater;
  testFiles = [ "modules/features/agents/difit/_tests/update-script.bats" ];
}
