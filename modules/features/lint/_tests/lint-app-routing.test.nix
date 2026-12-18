{ pkgs, testAppRoute }:
let
  owner = import ../_interface/app-set.nix { inherit pkgs; };
in
{
  testPublicMarkdownlintUsesOwnerDeclaration = testAppRoute owner "markdownlint";
  testPublicTextlintUsesOwnerDeclaration = testAppRoute owner "textlint";
}
