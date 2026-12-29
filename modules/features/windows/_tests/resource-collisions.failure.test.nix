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
  fileDirectoryCollision =
    directory:
    let
      file = ".config/tool";
      files.tool.files = [ { destination = file; } ];
      directories.tool.directories = [ directory ];
      fileClaim = group: claim "${group}/tool" "file" file;
      directoryClaim = group: claim "${group}/tool" "directory" directory;
    in
    {
      fileFirst = {
        expression = activations files directories;
        expectedFragment = expectedCollision (fileClaim "deployments") (directoryClaim "static");
      };
      directoryFirst = {
        expression = activations directories files;
        expectedFragment = expectedCollision (directoryClaim "deployments") (fileClaim "static");
      };
    };
  equal = fileDirectoryCollision ".config/tool";
  nested = fileDirectoryCollision ".config/tool/cache";
  cases = {
    fileAtRequiredDirectory = equal.fileFirst;
    directoryAtFile = equal.directoryFirst;
    fileAboveRequiredDirectory = nested.fileFirst;
    directoryBelowFile = nested.directoryFirst;
    requiredDirectoryBelowSyncedTree = {
      expression = activations {
        tool.trees = [ { destination = "a"; } ];
        tool.directories = [ "a/cache" ];
      } { };
      expectedFragment = expectedCollision (claim "deployments/tool" "tree" "a") (
        claim "deployments/tool" "directory" "a/cache"
      );
    };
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
