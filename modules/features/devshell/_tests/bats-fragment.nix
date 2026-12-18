{
  lib,
  pkgs,
  rustChecks,
}:
{
  group = "shellWrappers";
  nativeBuildInputs = [
    pkgs.jq
    rustChecks.nix-mutation-test-rust
  ];
  environment.NIX_MUTATION_TEST_BIN = lib.getExe rustChecks.nix-mutation-test-rust;
  testFiles = [ "modules/features/devshell/_tests/nix-mutation-test.bats" ];
}
