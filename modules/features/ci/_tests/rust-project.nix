{ mkProject, pkgs }:
mkProject {
  name = "gha-diag";
  root = ../_packages/gha-diag;
  package = pkgs.dotfilesPackages.gha-diag;
  clippyFlags = [ "--all-targets" ];
}
