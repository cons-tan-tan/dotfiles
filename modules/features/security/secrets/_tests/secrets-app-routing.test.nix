{
  pkgs,
  repoRoot,
  testAppRoute,
}:
let
  owner = import ../_interface/app-set.nix { inherit pkgs repoRoot; };
in
{
  testPublicApplySecretsUsesOwnerDeclaration = testAppRoute owner "apply-secrets";
}
