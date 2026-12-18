{
  entityContexts,
  contracts,
  flake,
  lib,
  pkgs,
}:
let
  inherit (entityContexts) linuxX86;
  inherit (entityContexts.darwin) username;
  integratedWslSystem = flake.nixosConfigurations.${linuxX86.nixosWsl}.config;
  darwinResult = flake.darwinConfigurations.${entityContexts.darwin.darwin};
  darwinSystem = darwinResult.config;

  context = {
    inherit
      darwinResult
      darwinSystem
      integratedWslSystem
      lib
      username
      ;
    darwin = darwinSystem.home-manager.users.${username};
    integratedWsl = integratedWslSystem.home-manager.users.${linuxX86.username};
    integratedWslAarch64System =
      flake.nixosConfigurations.${entityContexts.linuxAarch64.nixosWsl}.config;
    standaloneLinux = flake.homeConfigurations.${linuxX86.home.linux}.config;
    standaloneWsl = flake.homeConfigurations.${linuxX86.home.wsl}.config;
  };
  check =
    { name, source }:
    let
      descriptor = import ../../checks/_lib/call-descriptor.nix {
        inherit context source;
        kind = "Platform contract";
      };
    in
    if !builtins.isAttrs descriptor then
      throw "${toString source} must return a Platform contract descriptor"
    else if
      builtins.attrNames descriptor != [
        "actual"
        "expected"
      ]
    then
      throw "${toString source} Platform contract descriptor must contain exactly actual and expected"
    else
      {
        inherit name;
        path =
          assert lib.assertMsg (descriptor.actual == descriptor.expected) ''
            ${name} Platform contract mismatch:
            expected ${builtins.toJSON descriptor.expected}
            actual ${builtins.toJSON descriptor.actual}
          '';
          pkgs.runCommand "${name}-platform-contract" { } ''touch "$out"'';
      };
in
pkgs.linkFarm "platform-feature-contract" (map check contracts)
