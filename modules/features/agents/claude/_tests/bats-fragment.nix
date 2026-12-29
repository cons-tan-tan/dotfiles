{ pkgs }:
let
  claudeFixture = pkgs.writeShellApplication {
    name = "claude";
    derivationArgs.version = "2.1.157";
    text = ''
      : "''${TEST_TMPDIR:?}"
      printf 'path:%s\n' "$PATH" >"$TEST_TMPDIR/result"
      printf 'arg:%s\n' "$@" >>"$TEST_TMPDIR/result"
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
  environment.CLAUDE_WRAPPER_TEST_PACKAGE = testPackage;
  testFiles = [
    ./claude-hooks-migration.bats
    ./claude-wrapper.bats
  ];
  sourceFiles = [
    ../_scripts/migrate-hooks-directory.sh
    ../_packages/claude-code/claude-wrapper.sh
  ];
}
