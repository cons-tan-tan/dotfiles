{ pkgs }:
let
  claudeFixture = pkgs.writeShellApplication {
    name = "claude";
    derivationArgs.version = "2.1.157";
    text = ''
      [[ "$PATH" == "${pkgs.nodejs}/bin:/nonexistent" ]]
      printf '%s\0' "$@" >"''${BATS_TEST_TMPDIR:?}/argv"
    '';
  };
  herdrPluginFixture = pkgs.runCommand "herdr-plugin-fixture" { } ''
    mkdir -p "$out"
    touch "$out/plugin.json"
  '';
  testPackage = pkgs.callPackage ../_packages/claude-code/wrapped-package.nix {
    claudeCode = claudeFixture;
    herdrPlugin = herdrPluginFixture;
  };
in
{
  group = "shellWrappers";
  nativeBuildInputs = [ pkgs.coreutils ];
  environment = {
    CLAUDE_WRAPPER_TEST_PACKAGE = testPackage;
    CLAUDE_HERDR_PLUGIN_TEST = herdrPluginFixture;
  };
  testFiles = [
    ./claude-hooks-migration.bats
    ./claude-wrapper.bats
  ];
  sourceFiles = [ ../_scripts/migrate-hooks-directory.sh ];
}
