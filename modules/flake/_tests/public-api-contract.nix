{
  apps,
  darwinConfigurations,
  devShells,
  formatter,
  homeConfigurations,
  lib,
  nixosConfigurations,
  packages,
  pkgs,
  rootPackagesPresent,
  rootHestiaCiPresent,
  rootHydraCiPresent,
  systems,
}:
let
  sort = lib.sort builtins.lessThan;
  expectedSystems = sort [
    "aarch64-darwin"
    "aarch64-linux"
    "x86_64-linux"
  ];
  commonApps = [
    "apply-nix-settings"
    "apply-secrets"
    "build"
    "fmt"
    "markdownlint"
    "switch"
    "textlint"
    "update-pins"
  ];
  expectedApps = lib.genAttrs expectedSystems (
    system: sort (commonApps ++ lib.optional (lib.hasSuffix "-linux" system) "apply-winget")
  );
  expectedDevShells = lib.genAttrs expectedSystems (_: [
    "default"
    "rust"
  ]);
  expectedFlakeFilePackages = [
    "write-flake"
    "write-inputs"
    "write-lock"
  ];
  namesBySystem = builtins.mapAttrs (_: builtins.attrNames);
  invalidNames =
    valid: outputs: builtins.filter (name: !valid outputs.${name}) (builtins.attrNames outputs);
  invalidBySystem =
    valid: outputs:
    lib.concatMap (system: map (name: "${system}.${name}") (invalidNames valid outputs.${system})) (
      builtins.attrNames outputs
    );
  nonEmptyString = value: builtins.isString value && value != "";
  validApp =
    app:
    builtins.isAttrs app
    && (app.type or null) == "app"
    && nonEmptyString (app.program or null)
    && nonEmptyString (app.meta.description or null);
  actual = {
    systems = sort systems;
    appSystems = builtins.attrNames apps;
    appNames = namesBySystem apps;
    darwinConfigurations = builtins.attrNames darwinConfigurations;
    devShellSystems = builtins.attrNames devShells;
    devShellNames = namesBySystem devShells;
    formatterSystems = builtins.attrNames formatter;
    homeConfigurations = builtins.attrNames homeConfigurations;
    invalidFlakeFilePackages = invalidBySystem lib.isDerivation packages;
    invalidApps = invalidBySystem validApp apps;
    invalidDevShells = invalidBySystem lib.isDerivation devShells;
    invalidFormatters = invalidNames lib.isDerivation formatter;
    inherit
      rootHestiaCiPresent
      rootHydraCiPresent
      rootPackagesPresent
      ;
    packageNames = namesBySystem packages;
    packageSystems = builtins.attrNames packages;
    nixosConfigurations = builtins.attrNames nixosConfigurations;
  };
  expected = {
    systems = expectedSystems;
    appSystems = expectedSystems;
    appNames = expectedApps;
    darwinConfigurations = [ "constantan" ];
    devShellSystems = expectedSystems;
    devShellNames = expectedDevShells;
    formatterSystems = expectedSystems;
    homeConfigurations = [
      "constantan@linux-aarch64"
      "constantan@linux-x86_64"
      "constantan@wsl-aarch64"
      "constantan@wsl-x86_64"
    ];
    invalidFlakeFilePackages = [ ];
    invalidApps = [ ];
    invalidDevShells = [ ];
    invalidFormatters = [ ];
    packageNames = lib.genAttrs expectedSystems (_: expectedFlakeFilePackages);
    packageSystems = expectedSystems;
    rootPackagesPresent = true;
    rootHestiaCiPresent = true;
    rootHydraCiPresent = false;
    nixosConfigurations = [
      "wsl"
      "wsl-aarch64"
    ];
  };
in
assert lib.assertMsg (actual == expected) ''
  Flake public API contract mismatch:
  expected ${builtins.toJSON expected}
  actual ${builtins.toJSON actual}
'';
pkgs.runCommand "flake-public-api-contract" { } ''touch "$out"''
