{
  entityContexts,
  contracts,
  flake,
  lib,
  pkgs,
}:
let
  username = entityContexts.darwin.username;
  subjectUsername = entityContexts.linuxX86.username;
  standaloneLinuxResult = flake.homeConfigurations.${entityContexts.linuxX86.home.linux};
  standaloneLinux = standaloneLinuxResult.config;
  standaloneWsl = flake.homeConfigurations.${entityContexts.linuxX86.home.wsl}.config;
  integratedWslSystem = flake.nixosConfigurations.${entityContexts.linuxX86.nixosWsl}.config;
  integratedWsl = integratedWslSystem.home-manager.users.${subjectUsername};
  integratedWslAarch64System =
    flake.nixosConfigurations.${entityContexts.linuxAarch64.nixosWsl}.config;
  darwinResult = flake.darwinConfigurations.${entityContexts.darwin.darwin};
  darwinSystem = darwinResult.config;
  darwin = darwinSystem.home-manager.users.${entityContexts.darwin.username};

  context = {
    inherit
      darwin
      darwinResult
      darwinSystem
      integratedWsl
      integratedWslAarch64System
      integratedWslSystem
      lib
      standaloneLinux
      standaloneLinuxResult
      standaloneWsl
      username
      ;
  };
  check =
    { name, source }:
    let
      descriptor = import ../../checks/_lib/call-descriptor.nix {
        inherit context source;
        kind = "Platform contract";
      };
      descriptorNames = if builtins.isAttrs descriptor then builtins.attrNames descriptor else [ ];
    in
    if !builtins.isAttrs descriptor then
      throw "${toString source} must return a Platform contract descriptor"
    else if
      descriptorNames != [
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
