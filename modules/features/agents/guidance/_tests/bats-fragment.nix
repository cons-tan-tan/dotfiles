{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.coreutils
    pkgs.diffutils
  ];
  testFiles = [ ./windows-guidance-migration.bats ];
  sourceFiles = [ ../_scripts/migrate-windows-guidance.sh ];
}
