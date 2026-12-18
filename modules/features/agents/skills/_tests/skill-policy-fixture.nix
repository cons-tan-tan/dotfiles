{ lib }:
let
  inherit (import ../_lib/skill-policy.nix { inherit lib; }) prepareSkill;
  inherit (import ../_data/policy.nix { inherit lib; }) defaultInheritedFrontmatterFields;
  prepareWith =
    args:
    prepareSkill (
      {
        name = "demo";
        root = ../_lib;
        defaultInheritedFields = defaultInheritedFrontmatterFields;
      }
      // args
    );
in
{
  inherit prepareWith;
  prepare = customization: prepareWith { inherit customization; };
  prepareStrict =
    customization:
    prepareWith {
      inherit customization;
      requireExplicitFieldDecisions = true;
    };
}
