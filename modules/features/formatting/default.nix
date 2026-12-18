{
  inputs,
  lib,
  ...
}:
let
  ciCheck = import ../ci/_interface/check.nix { inherit lib; };
in
{
  imports = [
    inputs.treefmt-nix.flakeModule
    ../ci/_interface/options.nix
  ];

  perSystem =
    {
      pkgs,
      config,
      self',
      ...
    }:
    let
      appSet = import ./_interface/app-set.nix {
        inherit pkgs;
        inherit (self') formatter;
      };
      producer = ciCheck.mkBuildProducer {
        owner = "formatting checks";
        entries.treefmt = ciCheck.buildEntry (ciCheck.targets.linux "repo-quality") (
          config.treefmt.build.check config.treefmt.projectRoot
        );
      };
    in
    {
      treefmt = {
        flakeCheck = false;
        projectRootFile = "flake.nix";
        programs = {
          nixf-diagnose = {
            enable = true;
            autoFix = true;
          };
          nixfmt.enable = true;
          rustfmt.enable = true;
          shfmt.enable = true;
        };
        settings = {
          formatter.nixf-diagnose.priority = -1;
          global.excludes = [
            ".direnv/**"
            ".git/**"
            ".tack/default.nix"
            "*.lock"
            "result"
          ];
        };
      };
      inherit (appSet) apps;
      dotfiles.appValidationSets = [ appSet.validationsByName ];
      checks = producer.checks;
      dotfiles.ci.buildRouteProducers = [ { inherit (producer) owner routes; } ];
    };
}
