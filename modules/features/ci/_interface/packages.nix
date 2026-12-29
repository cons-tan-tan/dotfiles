{ pkgs }:
{
  gha-diag = pkgs.callPackage ../_packages/gha-diag { };
  inherit (pkgs) zizmor;
}
