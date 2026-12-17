{ lib }:
skill:
let
  heading = "Implementation scope";
  sections = lib.splitString "\n## " skill;
  isScope = section: builtins.head (lib.splitString "\n" section) == heading;
  scope = lib.findSingle isScope null null sections;
in
# Losing the closing heading would make the skill's editing instructions global.
assert lib.assertMsg (
  scope != null && lib.trim scope != heading && lib.hasInfix "\n## ${scope}\n## When invoked\n" skill
) "simplify: expected one non-empty Implementation scope followed by When invoked";
"## ${lib.trim scope}"
