{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = [ pkgs.coreutils ];
  testFiles = [ ./prepare-trash-directory.bats ];
  sourceFiles = [ ../_scripts/prepare-trash-directory.sh ];
}
