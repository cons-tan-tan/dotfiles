{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  deploy = import (repoRoot + "/modules/features/windows/_interface/deploy.nix") {
    inherit lib;
    pkgs = { };
  };
  activations =
    deployments: staticResources:
    builtins.attrNames (
      deploy.mkActivations {
        root = "/mnt/c/Users/test";
        inherit deployments staticResources;
      }
    );
  claim = owner: kind: destination: {
    inherit destination kind owner;
  };
  expectedCollision =
    left: right:
    "Windows companion resource destinations have multiple owners: ${
      builtins.toJSON [ { inherit left right; } ]
    }";
  cases = {
    duplicateFileDestination = {
      expression = activations {
        first.files = [ { destination = ".config/shared"; } ];
        second.files = [ { destination = ".config/shared"; } ];
      } { };
      expectedFragment = expectedCollision (claim "deployments/first" "file" ".config/shared") (
        claim "deployments/second" "file" ".config/shared"
      );
    };
    fileTreeDestinationCollision = {
      expression = activations {
        fileOwner.files = [ { destination = ".config/shared"; } ];
        treeOwner.trees = [ { destination = ".config/shared"; } ];
      } { };
      expectedFragment = expectedCollision (claim "deployments/fileOwner" "file" ".config/shared") (
        claim "deployments/treeOwner" "tree" ".config/shared"
      );
    };
    nestedDeploymentDestinations = {
      expression =
        activations
          {
            claude.files = [ { destination = ".claude/settings.json"; } ];
          }
          {
            claude.trees = [ { destination = ".claude"; } ];
          };
      expectedFragment = expectedCollision (claim "deployments/claude" "file" ".claude/settings.json") (
        claim "static/claude" "tree" ".claude"
      );
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression
