{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = with pkgs; [
    coreutils
    diffutils
    git
    jq
  ];
  environment.WATCHEXEC_UPDATE_TEST_FIXTURE = "1";
  testFiles = [ ./update-script.bats ];
  sourceFiles = [ ../_scripts/update.sh ];
}
