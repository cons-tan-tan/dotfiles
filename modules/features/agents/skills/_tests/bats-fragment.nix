{ pkgs, repoRoot }:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.jq
    pkgs.python3
    pkgs.uv
  ];
  testFiles = [ ./codex-weekly-limit.bats ];
  sourceFiles = [ (repoRoot + "/agents/skills/codex-weekly-limit/scripts/weekly_limit.py") ];
}
