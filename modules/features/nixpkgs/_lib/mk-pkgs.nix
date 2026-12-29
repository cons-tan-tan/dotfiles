{
  inputs,
  mkOverlays,
  extraOverlays ? [ ],
  unfreePackageNames ? [ ],
}:
system:
import inputs.nixpkgs {
  inherit system;
  config.allowUnfreePredicate =
    package: builtins.elem (inputs.nixpkgs.lib.getName package) unfreePackageNames;
  overlays = mkOverlays { inherit inputs system; } ++ extraOverlays;
}
