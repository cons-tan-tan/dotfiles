{
  flake,
  pkgs,
  repoRoot,
  ...
}:
let
  system = pkgs.stdenv.hostPlatform.system;
  expected = import ../_interface/app-set.nix { inherit pkgs repoRoot; };
in
{
  testPublicApplySecretsAppUsesOwnerDeclaration = {
    expr = flake.apps.${system}.apply-secrets.program;
    expected = expected.apps.apply-secrets.program;
  };

  testPublicApplySecretsValidationUsesOwnerDeclaration = {
    expr = toString flake.checks.${system}.app-scripts.entries.apply-secrets;
    expected = toString expected.validationsByName.apply-secrets;
  };
}
