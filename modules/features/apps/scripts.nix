{ flake-parts-lib, lib, ... }:
let
  mergeValidations = import ./_interface/validation-producers.nix { inherit lib; };
  validateNames = import ./_interface/validation-names.nix;
  ciCheck = import ../ci/_interface/check.nix { inherit lib; };
in
{
  imports = [ ../ci/_interface/options.nix ];
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.dotfiles.appValidationSets = lib.mkOption {
      type = lib.types.listOf (lib.types.lazyAttrsOf lib.types.package);
      default = [ ];
      internal = true;
      description = "Validation derivations contributed alongside public apps.";
    };
  };
  config.perSystem =
    { config, pkgs, ... }:
    let
      validations = mergeValidations config.dotfiles.appValidationSets;
      validationNames = validateNames {
        apps = config.apps;
        inherit validations;
      };
      gate = pkgs.linkFarm "app-scripts" validations // {
        paths = builtins.attrValues validations;
        inherit validationNames;
      };
      producer = builtins.seq validationNames (
        ciCheck.mkBuildProducer {
          owner = "app validation checks";
          entries.app-scripts = ciCheck.buildEntry (ciCheck.targets.bySystem {
            darwin = "configurations";
            linux = "repo-quality";
          }) gate;
        }
      );
    in
    {
      checks = producer.checks;
      dotfiles.ci.buildRouteProducers = [ { inherit (producer) owner routes; } ];
    };
}
