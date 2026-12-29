{ pkgs }:
{
  group = "shellWrappers";
  nativeBuildInputs = with pkgs; [
    coreutils
    git
    jq
    patch
    perl
    ripgrep
  ];
  environment.SHELLFIRM_UPDATE_TEST_FIXTURE = "1";
  testFiles = [ ./update-shellfirm.bats ];
  sourceFiles = [
    ../_scripts/update-shellfirm.sh
    ../_packages/shellfirm/ratatui-0.30.patch
  ];
}
