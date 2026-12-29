{
  lib,
  pkgs,
  repoRoot,
}:
{
  name = "direnv-local-integration";
  testFiles = [ ./direnv-local.bats ];
  sourceFiles = [ (repoRoot + "/modules/features/checks/_interface/bats/test-helper.bash") ];
  nativeBuildInputs = [
    pkgs.direnv
    pkgs.git
    pkgs.jq
  ];
  environment = {
    DIRENV_LOCAL_TEST_BIN = lib.getExe pkgs.direnv;
    DIRENVRC_TEST_FILE = ../_scripts/direnvrc.sh;
  };
}
