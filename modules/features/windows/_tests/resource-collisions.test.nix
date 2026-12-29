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

  testSharedDirectoriesAndFileSiblingsAreAccepted = {
    expr = builtins.attrNames (
      deploy.mkActivations {
        root = "/mnt/c/Users/test";
        deployments.tool = {
          directories = [ ".config" ];
          files = [ { destination = ".config/settings"; } ];
        };
        staticResources.shared = {
          directories = [
            ".config"
            ".config/settings.d"
            ".config/templates"
            ".config/shared/nested"
          ];
          trees = [ { destination = ".config/templates"; } ];
        };
      }
    );
    expected = [
      "deployWindowsCompanion"
      "deployWindowsCompanionStatic"
    ];
  };
}
