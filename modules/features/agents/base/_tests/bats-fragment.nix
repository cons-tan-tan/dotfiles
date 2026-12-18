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
  testFiles = [ "modules/features/agents/base/_tests/update-shellfirm.bats" ];
  sourceFiles = [
    "modules/features/agents/base/_scripts/update-shellfirm.sh"
    "modules/features/agents/base/_packages/shellfirm/ratatui-0.30.patch"
  ];
}
