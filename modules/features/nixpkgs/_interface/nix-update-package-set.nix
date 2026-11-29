{
  system ? builtins.currentSystem,
  ...
}:
let
  inputs = import ../../../../.tack;
  inherit (import ./.) mkPkgs;
in
(mkPkgs { inherit inputs; } system).dotfilesPackages
