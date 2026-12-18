{ lib, subjects }:
{
  group = "shellWrappers";
  nativeBuildInputs = [ subjects.nixMutationTest ];
  environment.NIX_MUTATION_TEST_BIN = lib.getExe subjects.nixMutationTest;
  testFiles = [ "modules/features/devshell/_tests/nix-mutation-test.bats" ];
}
