{
  entityContexts,
  contracts,
  flake,
  inputs,
  lib,
  pkgs,
}:
let
  loadContract = import ../_lib/home-contract-protocol.nix;
  context = {
    inherit inputs lib;
    inherit (entityContexts.linuxX86) username;
  };
  factsFrom = context: {
    inherit (context)
      environment
      standalone
      system
      windows
      ;
    homeDirectory = context.homedir;
    registryPath = context.source;
  };
  standalone =
    home:
    lib.nameValuePair "home:${home.outputName}" {
      inherit (flake.homeConfigurations.${home.outputName}) config pkgs;
      facts = factsFrom home;
    };
  integrated =
    kind: configurations: host:
    let
      configuration = configurations.${host.outputName};
    in
    lib.nameValuePair "${kind}:${host.outputName}" {
      config = configuration.config.home-manager.users.${host.username};
      inherit (configuration) pkgs;
      facts = factsFrom host;
    };
  linuxEntries =
    target:
    map standalone (builtins.attrValues target.contexts.home)
    ++ [ (integrated "nixos" flake.nixosConfigurations target.contexts.nixosWsl) ];
  targets = builtins.listToAttrs (
    linuxEntries entityContexts.linuxX86
    ++ linuxEntries entityContexts.linuxAarch64
    ++ [ (integrated "darwin" flake.darwinConfigurations entityContexts.darwin.contexts.darwin) ]
  );

  check =
    { name, source }:
    let
      contract = loadContract { inherit context name source; };
      actual = lib.mapAttrs (_: contract.describe) targets;
      expected = lib.mapAttrs (_: target: contract.expected target.facts) targets;
    in
    {
      inherit name;
      path =
        assert lib.assertMsg (actual == expected) ''
          ${contract.name} mismatch:
          expected ${builtins.toJSON expected}
          actual ${builtins.toJSON actual}
        '';
        pkgs.runCommand contract.name { } ''touch "$out"'';
    };
in
pkgs.linkFarm "home-feature-contract" (map check contracts)
