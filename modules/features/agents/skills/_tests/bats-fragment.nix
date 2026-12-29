{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.jq
    pkgs.python3
    pkgs.uv
  ];
  testFiles = [ "modules/features/agents/skills/_tests/codex-weekly-limit.bats" ];
  sourceFiles = [ "agents/skills/codex-weekly-limit/scripts/weekly_limit.py" ];
}
