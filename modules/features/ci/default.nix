{
  config,
  lib,
  withSystem,
  ...
}:
let
  ciCheck = import ./_interface/check.nix { inherit lib; };
  validationCheckName = "hestia-job-contract";
  # Hestia must omit these checks without forcing their values. A dedicated
  # definition source lets the contract reject later overrides by name alone.
  evaluationCompleteDefinitionOwner = "feature/ci evaluation-complete check materializer";
  forSystems = f: lib.genAttrs config.systems (system: withSystem system f);
  hestiaOnly = lib.getAttrs ciCheck.systemNames;
  checksBySystem = forSystems ({ config, ... }: config.checks);
  checkNamesBySystem = lib.mapAttrs (_: builtins.attrNames) checksBySystem;
  checkDefinitionsBySystem = forSystems ({ options, ... }: options.checks.definitionsWithLocations);
  evaluationCompleteBySystem = forSystems (
    { config, ... }:
    ciCheck.composeEvaluationCompleteProducers config.dotfiles.ci.evaluationCompleteCheckProducers
  );
  evaluationCompleteCheckNamesBySystem = lib.mapAttrs (
    _: composition: composition.checkNames
  ) evaluationCompleteBySystem;
  buildRoutesBySystem = forSystems (
    { config, ... }: ciCheck.composeRouteProducers config.dotfiles.ci.buildRouteProducers
  );
  validation =
    builtins.seq
      (ciCheck.validateEvaluationCompleteDefinitions {
        inherit checkDefinitionsBySystem evaluationCompleteCheckNamesBySystem;
        expectedFile = evaluationCompleteDefinitionOwner;
      })
      (
        ciCheck.validateCheckManifest {
          inherit buildRoutesBySystem checkNamesBySystem evaluationCompleteCheckNamesBySystem;
        }
      );
in
{
  imports = [ ./_interface/options.nix ];

  config = {
    perSystem =
      {
        pkgs,
        system,
        ...
      }:
      {
        dotfiles.ci.evaluationCompleteCheckProducers = lib.optionals (system == "x86_64-linux") [
          {
            owner = "CI validation";
            checks.${validationCheckName} = builtins.seq validation (
              pkgs.runCommand validationCheckName { } ''touch "$out"''
            );
          }
        ];

        checks = lib.mkDefinition {
          file = evaluationCompleteDefinitionOwner;
          value = evaluationCompleteBySystem.${system}.checks;
        };
      };

    flake.modules.homeManager.ci-tools =
      { pkgs, ... }:
      {
        key = "modules/features/ci/default.nix#homeManager.ci-tools";

        home.packages = [
          pkgs.pinact
          pkgs.dotfilesPackages.gha-diag
          pkgs.dotfilesPackages.zizmor
        ];
      };

    flake.lib.hestiaJobs.ci = builtins.seq validation (
      ciCheck.mkHestiaJobs {
        checksBySystem = hestiaOnly checksBySystem;
        evaluationCompleteCheckNamesBySystem = hestiaOnly evaluationCompleteCheckNamesBySystem;
        routesBySystem = hestiaOnly buildRoutesBySystem;
      }
    );
  };
}
