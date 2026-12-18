{ pkgs }:
let
  profiles = import ./commit-profiles-fixture.nix { inherit pkgs; };
in
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.git
    pkgs.jq
  ];
  environment = {
    COMMIT_PROFILE_TEST_SELECTOR = pkgs.lib.getExe profiles.selector;
    CODEX_COMMIT_CONTEXT_TEST_HOOK = pkgs.lib.getExe profiles.codexHook;
  };
  testFiles = [ "modules/features/agents/skills/_tests/commit-profiles.bats" ];
  sourceFiles = [ "modules/features/agents/skills/_packages/commit-profiles/select-profile.sh" ];
}
