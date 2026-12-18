{ lib }:
let
  deploy = import ../_interface/deploy.nix {
    inherit lib;
    pkgs = { };
  };
in
{
  testDistinctOwnerDestinationsAreAccepted = {
    expr = builtins.attrNames (
      deploy.mkActivations {
        root = "/mnt/c/Users/test";
        staticResources = {
          claude.trees = [ { destination = ".claude/commands"; } ];
          guidance.files = [ { destination = ".claude/CLAUDE.md"; } ];
        };
        deployments = { };
      }
    );
    expected = [ "deployWindowsCompanionStatic" ];
  };
}
