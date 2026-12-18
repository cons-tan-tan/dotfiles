{ mkProject, pkgs }:
let
  root = ../_packages/safe-fetch;
  inherit (pkgs.callPackage root { }) core;
in
mkProject {
  name = "safe-fetch";
  inherit root;
  clippyPackage = core;
  package = pkgs.linkFarm "safe-fetch-rust" {
    inherit core;
    inherit (pkgs.dotfilesPackages) curl-fetch;
  };
}
