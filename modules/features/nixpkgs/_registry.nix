# Each feature owns its package and family shapes. Check names here so
# collisions fail without forcing package values from the final overlay.
{
  hostPlatform,
  inputs,
  lib,
  pkgs,
}:
let
  tack = inputs.tack.packages.${hostPlatform.system}.default;
  tackUpdate = name: [
    (lib.getExe tack)
    "update"
    name
  ];
  pinVersion =
    name:
    let
      pin = inputs._meta.${name};
    in
    pin.version or "0.0.0+${pin.rev or "unversioned"}";
  releaseFor =
    group:
    let
      pin = "${group}-${hostPlatform.system}";
      # Downstream follows replace the metadata, but platform membership belongs to this pinset.
      assets = lib.filterAttrs (_: meta: meta.group or null == group && meta.type == "fixed") (
        builtins.intersectAttrs inputs._meta (import ../../../.tack)._meta
      );
    in
    {
      src = inputs.${pin};
      version = pinVersion pin;
      platforms = map (lib.removePrefix "${group}-") (builtins.attrNames assets);
      updateScript = tackUpdate group;
    };
  networkPackageSources = import ../network/_interface/package-sources.nix;
  safeFetch = pkgs.callPackage networkPackageSources.safeFetch { };
  git = import ../git/_interface/packages.nix {
    inherit pkgs releaseFor;
    safeFetchCore = safeFetch.core;
  };
  packageSets = [
    (import ../agents/_interface/packages.nix {
      inherit
        hostPlatform
        inputs
        lib
        pinVersion
        pkgs
        releaseFor
        tack
        tackUpdate
        ;
      ghApiGet = git.gh-api-get;
    })
    (import ../ci/_interface/packages.nix { inherit pkgs; })
    git
    { curl-fetch = safeFetch.curlFetch; }
    (import ../platform/_interface/packages.nix { inherit hostPlatform lib pkgs; })
    (import ../security/_interface/packages.nix { inherit hostPlatform lib pkgs; })
  ];
  duplicateNames = import ../../_lib/duplicate-names.nix { inherit lib; };
  duplicates = duplicateNames (lib.concatMap builtins.attrNames packageSets);
in
assert lib.assertMsg (
  duplicates == [ ]
) "dotfilesPackages names must be unique across features: ${builtins.toJSON duplicates}";
lib.mergeAttrsList packageSets
