{
  ciCheck,
  configurationTargets,
  evalInventory,
  files,
  flake,
  inputs,
  lib,
  pkgs,
  repoRoot,
  testDiscovery,
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  currentTargets = configurationTargets.${system};
  inherit (currentTargets) username;
  testContext = {
    inherit
      ciCheck
      configurationTargets
      flake
      inputs
      lib
      pkgs
      repoRoot
      username
      ;
    homeManager = inputs.home-manager;
    llmAgents = inputs.llm-agents;
    repositoryFiles = files;
  };
  eval = import ./eval {
    inventory = evalInventory;
    inherit
      ciCheck
      lib
      pkgs
      repoRoot
      testContext
      testDiscovery
      ;
  };
  rust = import ./rust.nix {
    inherit
      ciCheck
      files
      lib
      pkgs
      repoRoot
      ;
    advisoryDb = inputs.rustsec-advisory-db;
    advisoryDbLastModified = inputs._meta.rustsec-advisory-db.lastModified;
  };
  bats = import ./bats {
    inherit
      ciCheck
      files
      lib
      pkgs
      repoRoot
      username
      ;
    publicApps = flake.apps.${system};
    inherit (rust) subjects;
  };
  manual = import ./manual.nix {
    inherit
      ciCheck
      currentTargets
      flake
      inputs
      lib
      pkgs
      repoRoot
      username
      ;
    inherit (files) descriptors;
    inherit (rust) subjects;
  };
in
{
  inherit (eval) evaluationCompleteProducers;
  buildProducers =
    eval.buildProducers
    ++ [
      rust.producer
      bats.producer
    ]
    ++ manual.producers;
}
