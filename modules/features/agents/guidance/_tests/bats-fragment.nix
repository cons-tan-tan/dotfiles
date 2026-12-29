{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.diffutils
  ];
  testFiles = [ "modules/features/agents/guidance/_tests/windows-guidance-migration.bats" ];
  sourceFiles = [ "modules/features/agents/guidance/_scripts/migrate-windows-guidance.sh" ];
}
