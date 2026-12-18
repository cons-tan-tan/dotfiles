{
  advisoryDb,
  advisoryDbLastModified,
  ciCheck,
  configurationTargets,
  evalInventory,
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
  modulesRoot = repoRoot + "/modules";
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
      lib
      modulesRoot
      pkgs
      repoRoot
      ;
  };
  bats = import ./bats {
    inherit
      ciCheck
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
