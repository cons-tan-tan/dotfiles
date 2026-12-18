{ lib, subjects }:
{
  group = "shellWrappers";
  fixture = {
    nativeBuildInputs = [ subjects.nixMutationTest ];
    environment.NIX_MUTATION_TEST_BIN = lib.getExe subjects.nixMutationTest;
    requiredEnvironment = [ "NIX_MUTATION_TEST_BIN" ];
  };
  shard = {
    testFiles = [ "modules/features/devshell/_tests/nix-mutation-test.bats" ];
    sourceFiles = [ ];
  };
}
