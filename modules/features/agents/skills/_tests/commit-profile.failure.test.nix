{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  original = builtins.readFile (repoRoot + "/agents/skills/commit/SKILL.md");
  step = "2. Original\n\n3. ";
  transform =
    text:
    import ../_lib/commit-profile.nix {
      inherit lib;
      original = text;
      arguments = {
        introduction = "Introduction";
        originalStep = "Original";
        granularity = "replacement";
      };
    };
  cases = {
    missingAnchor = {
      expression = transform original;
      expectedFragment = "commit profile: expected exactly one granularity anchor";
    };
    repeatedAnchor = {
      expression = transform (original + step + step);
      expectedFragment = "commit profile: expected exactly one granularity anchor";
    };
  };
in
if caseName == null then cases else cases.${caseName}.expression
