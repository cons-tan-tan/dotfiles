{ pkgs, testAppRoute }:
let
  owner = (import ../_interface).mkAppSet { inherit pkgs; };
in
{
  testPublicUpdatePinsUsesOwnerDeclaration = testAppRoute owner "update-pins";
}
