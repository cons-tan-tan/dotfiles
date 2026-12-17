{
  caseName,
  nixpkgsPath,
  repoRoot,
}:
let
  lib = import (nixpkgsPath + "/lib");
  extract = import (repoRoot + "/modules/features/agents/guidance/_lib/implementation-rule.nix") {
    inherit lib;
  };
  invalid = skill: {
    expression = extract skill;
    expectedFragment = "simplify: expected one non-empty Implementation scope followed by When invoked";
  };
  heading = "\n## Implementation scope";
  scope = heading + "\n\nShared.\n";
  invocation = "\n## When invoked\n\nEdit directly.\n";
  cases = {
    missingScope = invalid invocation;
    emptyScope = invalid (heading + "\n" + invocation);
    duplicateScope = invalid (scope + scope + invocation);
    adjacentScopes = invalid (heading + scope + invocation);
    immediateInvocation = invalid (heading + invocation + invocation);
    missingInvocationHeading = invalid (scope + "\nEdit directly.\n");
    interveningSection = invalid (scope + "\n## Other\n" + invocation);
  };
in
if caseName == null then cases else cases.${caseName}.expression
