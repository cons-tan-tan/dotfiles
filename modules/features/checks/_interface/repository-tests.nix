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
  rustCatalog = import ./rust-projects.nix {
    inherit
      ciCheck
      files
      lib
      pkgs
      repoRoot
      ;
  };
  testContext = {
    inherit
      ciCheck
      configurationTargets
      flake
      inputs
      lib
      pkgs
      repoRoot
      rustCatalog
      username
      ;
    homeManager = inputs.home-manager;
    llmAgents = inputs.llm-agents;
    repositoryFiles = files;
    testAppRoute = import ../../apps/_interface/test-app-route.nix { inherit flake system; };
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
  rustProducer = import ./rust.nix {
    inherit
      ciCheck
      lib
      pkgs
      repoRoot
      rustCatalog
      ;
    advisoryDb = inputs.rustsec-advisory-db;
    advisoryDbLastModified = inputs._meta.rustsec-advisory-db.lastModified;
  };
  batsProducer = import ./bats {
    inherit
      ciCheck
      files
      lib
      pkgs
      repoRoot
      username
      ;
    publicApps = flake.apps.${system};
    rustChecks = rustProducer.checks;
  };
  manualProducers = import ./manual.nix {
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
  };
in
{
  inherit (eval) evaluationCompleteProducers;
  buildProducers =
    eval.buildProducers
    ++ [
      rustProducer
      batsProducer
    ]
    ++ manualProducers;
}
