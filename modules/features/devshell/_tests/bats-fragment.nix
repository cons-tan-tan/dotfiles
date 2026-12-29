{
  lib,
  pkgs,
  rustChecks,
}:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.gitMinimal
    pkgs.jq
  ];
  environment.NIX_MUTATION_TEST_BIN = lib.getExe rustChecks.nix-mutation-test-rust;
  testFiles = [ "modules/features/devshell/_tests/nix-mutation-test.bats" ];
}
