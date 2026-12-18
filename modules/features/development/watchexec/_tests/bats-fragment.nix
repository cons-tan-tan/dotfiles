{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = with pkgs; [
    coreutils
    git
    jq
  ];
  environment.WATCHEXEC_UPDATE_TEST_FIXTURE = "1";
  testFiles = [ "modules/features/development/watchexec/_tests/update-script.bats" ];
  sourceFiles = [ "modules/features/development/watchexec/_scripts/update.sh" ];
}
