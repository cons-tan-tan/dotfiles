{
  advisoryDb,
  advisoryDbLastModified,
  ciCheck,
  configurationTargets,
  evalInventory,
  files,
  flake,
  homeManager,
  inputs,
  lib,
  llmAgents,
  pkgs,
  publicApps,
  repoRoot,
  testDiscovery,
  username,
  reservedCheckNames ? [ ],
}:
let
  currentTargets = configurationTargets.${pkgs.stdenv.hostPlatform.system};
  testContext = {
    inherit
      ciCheck
      configurationTargets
      flake
      homeManager
      inputs
      lib
      llmAgents
      pkgs
      repoRoot
      username
      ;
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
      advisoryDb
      advisoryDbLastModified
      ciCheck
      files
      lib
      pkgs
      repoRoot
      ;
  };
  bats = import ./bats {
    inherit
      ciCheck
      files
      lib
      pkgs
      publicApps
      repoRoot
      username
      ;
    subjects = rust.subjects;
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
    subjects = rust.subjects;
  };
  evaluationCompleteComposition = ciCheck.composeEvaluationCompleteProducers eval.evaluationCompleteProducers;
  buildComposition = ciCheck.composeBuildProducers {
    producers =
      eval.buildProducers
      ++ [
        rust.producer
        bats.producer
      ]
      ++ manual.producers;
    reservedCheckNames = reservedCheckNames ++ evaluationCompleteComposition.checkNames;
  };
in
{
  buildChecks = buildComposition.checks;
  buildRoutes = buildComposition.routes;
  evaluationCompleteChecks = evaluationCompleteComposition.values;
}
