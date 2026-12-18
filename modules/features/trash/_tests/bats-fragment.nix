{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = [ pkgs.coreutils ];
  testFiles = [ "modules/features/trash/_tests/prepare-trash-directory.bats" ];
  sourceFiles = [ "modules/features/trash/_scripts/prepare-trash-directory.sh" ];
}
