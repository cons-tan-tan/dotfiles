let
  packageArgs = builtins.functionArgs (import ../_packages/herdr/package.nix);
  fixtureRelease = {
    version = "1.2.3";
  };
  fixtureFamily = import ../_packages/herdr/default.nix {
    release = fixtureRelease;
    source = null;
    callPackage =
      path: args:
      if path == ../_packages/herdr/package.nix then
        {
          package = args.release.version;
          platforms = [ ];
          src = null;
          version = args.release.version;
        }
      else
        { };
  };
in
{
  testHerdrFamilyForwardsRelease = {
    expr = fixtureFamily.package;
    expected = fixtureRelease.version;
  };

  testLlmAgentsIsNotAccepted = {
    expr = builtins.hasAttr "llm-agents" packageArgs;
    expected = false;
  };
}
