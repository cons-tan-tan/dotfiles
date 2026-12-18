{
  pkgs,
  testAppRoute,
  username,
}:
let
  owner = import ../_interface/app-set.nix { inherit pkgs username; };
in
{
  testPublicApplyNixSettingsUsesOwnerDeclaration = testAppRoute owner "apply-nix-settings";
}
