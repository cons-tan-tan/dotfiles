{
  config,
  inputs,
  lib,
  ...
}:
let
  ciCheck = import ../ci/_interface/check.nix { inherit lib; };
  repoRoot = ../../..;
  inherit (config) flake;
  configurationTargets = config.dotfiles.targets;
  entityContexts = {
    darwin = configurationTargets.aarch64-darwin;
    linuxX86 = configurationTargets.x86_64-linux;
    linuxAarch64 = configurationTargets.aarch64-linux;
  };
  testDiscovery = import ./_lib/test-discovery.nix { inherit lib; };
  files = testDiscovery.discoverRepository repoRoot;
  evalInventory = import ./_interface/eval/inventory.nix {
    inherit testDiscovery;
    inherit (files) moduleTests;
  };
  externallyOwnedCheckNames = [
    "app-scripts"
    "check-flake-file"
    "claude-userprofile-contract"
    "configuration-ownership-contract"
    "darwin-nh-cleanup-contract"
    "darwin-system"
    "home-linux"
    "home-wsl"
    "hestia-job-contract"
    "nixos-wsl-contract"
    "nixos-wsl-system"
    "nixos-wsl-tarball-builder"
    "treefmt"
  ];
in
{
  imports = [ ../ci/_interface/options.nix ];
  perSystem =
    { pkgs, system, ... }:
    let
      runContracts = system == "x86_64-linux";
      contractArgs = {
        inherit
          entityContexts
          flake
          lib
          pkgs
          ;
      };
      moduleSuites =
        (import ./_lib/eval/module-suite-harness.nix {
          inherit
            ciCheck
            inputs
            lib
            pkgs
            repoRoot
            ;
        }).producer
          evalInventory.moduleSuiteFiles;
      contracts = {
        ci-required-gates-contract = import ../ci/_tests/required-gates-contract.nix {
          checks = flake.checks;
          inherit lib pkgs;
        };
        home-feature-contract = import ./_interface/home-contract.nix (
          contractArgs
          // {
            inherit inputs;
            contracts = files.contracts "Home";
          }
        );
        platform-feature-contract = import ../platform/_tests/feature-contract.nix (
          contractArgs
          // {
            contracts = files.contracts "Platform";
          }
        );
        flake-public-api-contract = import ../../flake/_tests/public-api-contract.nix {
          inherit lib pkgs;
          systems = config.systems;
          inherit (flake)
            apps
            darwinConfigurations
            devShells
            formatter
            homeConfigurations
            nixosConfigurations
            packages
            ;
          rootPackagesPresent = flake ? packages;
          rootHestiaCiPresent = flake ? lib.hestiaJobs.ci;
          rootHydraCiPresent = flake ? hydraJobs.ci;
        };
      };
      tests = import ./_interface/repository-tests.nix {
        inherit
          ciCheck
          configurationTargets
          evalInventory
          files
          flake
          inputs
          lib
          pkgs
          repoRoot
          testDiscovery
          ;
      };
      evaluation = ciCheck.composeEvaluationCompleteProducers (
        lib.optionals runContracts [
          {
            owner = "repository base checks";
            checks = contracts;
          }
          {
            owner = "Module suites";
            checks = moduleSuites.evaluationCompleteChecks;
          }
        ]
        ++ tests.evaluationCompleteProducers
      );
      build = ciCheck.composeBuildProducers {
        producers =
          lib.optionals runContracts [
            (ciCheck.mkBuildProducer {
              owner = "repository base checks";
              entries.windows-class-contract = ciCheck.buildEntry (ciCheck.targets.linux "configurations") (
                import ../windows/_tests/class-contract.nix contractArgs
              );
            })
            (ciCheck.mkBuildProducer {
              owner = "Module suites";
              entries = moduleSuites.buildEntries;
            })
          ]
          ++ tests.buildProducers;
        reservedCheckNames = externallyOwnedCheckNames ++ evaluation.checkNames;
      };
    in
    {
      inherit (build) checks;
      dotfiles.ci = {
        evaluationCompleteCheckProducers = [
          {
            owner = "repository checks";
            checks = evaluation.values;
          }
        ];
        buildRouteProducers = [
          {
            owner = "repository checks";
            inherit (build) routes;
          }
        ];
      };
    };
}
