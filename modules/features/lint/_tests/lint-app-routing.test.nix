{ flake, pkgs, ... }:
let
  system = pkgs.stdenv.hostPlatform.system;
  expected = import ../_interface/app-set.nix { inherit pkgs; };
in
{
  testPublicLintAppsUseOwnerDeclaration = {
    expr = {
      markdownlint = flake.apps.${system}.markdownlint.program;
      textlint = flake.apps.${system}.textlint.program;
    };
    expected = {
      markdownlint = expected.apps.markdownlint.program;
      textlint = expected.apps.textlint.program;
    };
  };

  testPublicLintValidationsUseOwnerDeclaration = {
    expr = builtins.mapAttrs (
      name: _: toString flake.checks.${system}.app-scripts.entries.${name}
    ) expected.validationsByName;
    expected = builtins.mapAttrs (_: toString) expected.validationsByName;
  };
}
