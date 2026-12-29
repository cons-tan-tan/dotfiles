{
  flake,
  inputs,
  lib,
  pkgs,
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  fixture = inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    imports = [
      ../../../flake/systems.nix
      ../../nixpkgs
      ../scripts.nix
    ];
    perSystem = { pkgs, system, ... }: {
      imports =
        map
          (name: {
            apps.${name} = {
              type = "app";
              meta.description = "${name} validation fixture";
              program = "/bin/true";
            };
            dotfiles.appValidationSets = [
              {
                ${name} =
                  if system == "aarch64-darwin" then
                    throw "listing checks forced the ${name} validation"
                  else
                    pkgs.writeText name system;
              }
            ];
          })
          [
            "shared"
            "${system}-only"
          ];
    };
  };
  gates = {
    x86 = fixture.checks.x86_64-linux.app-scripts;
    arm = fixture.checks.aarch64-linux.app-scripts;
  };
in
{
  testListingChecksLeavesValidationPackagesLazy = {
    expr = builtins.attrNames fixture.checks.aarch64-darwin;
    expected = [ "app-scripts" ];
  };
  testMergedProducersReachFinalValidationGate = {
    expr = lib.mapAttrs (_: gate: gate.validationNames) gates;
    expected = {
      x86 = [
        "shared"
        "x86_64-linux-only"
      ];
      arm = [
        "aarch64-linux-only"
        "shared"
      ];
    };
  };
  testSystemSpecificContributionsStayIsolated = {
    expr = lib.mapAttrs (_: gate: lib.zipAttrs (map (p: { ${p.name} = p.system; }) gate.paths)) gates;
    expected = {
      x86 = {
        shared = [ "x86_64-linux" ];
        x86_64-linux-only = [ "x86_64-linux" ];
      };
      arm = {
        aarch64-linux-only = [ "aarch64-linux" ];
        shared = [ "aarch64-linux" ];
      };
    };
  };
  testLivePublicAppsAndValidationsHaveExactNames = {
    expr = flake.checks.${system}.app-scripts.validationNames;
    expected = builtins.attrNames flake.apps.${system};
  };
  testHostScriptsValidateThePublishedPrograms =
    let
      hostApps = [
        "build"
        "switch"
      ]
      ++ lib.optional pkgs.stdenv.hostPlatform.isLinux "apply-winget";
    in
    {
      expr = lib.genAttrs hostApps (name: lib.getExe flake.checks.${system}.app-scripts.entries.${name});
      expected = lib.genAttrs hostApps (name: flake.apps.${system}.${name}.program);
    };
}
