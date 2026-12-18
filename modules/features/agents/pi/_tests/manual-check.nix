{
  ciCheck,
  pkgs,
  repositoryHome,
}:
let
  piAgentCommandGuard = repositoryHome.home.file.".pi/agent/extensions/agent-command-guard.ts".source;
in
{
  owner = "Pi package checks";
  artifacts = [ ];
  buildEntries = {
    pi-package-layout = ciCheck.buildEntry (ciCheck.targets.both "package-smoke") (
      pkgs.runCommand "pi-package-layout" { } ''
        test -f ${pkgs.pi}/libexec/pi/package.json
        test -x ${pkgs.pi}/libexec/pi/pi
        touch "$out"
      ''
    );
    pi-command-guard-extension = ciCheck.buildEntry (ciCheck.targets.both "rust-and-bats") (
      pkgs.runCommand "pi-command-guard-extension"
        {
          nativeBuildInputs = [ pkgs.pi ];
        }
        ''
          export PI_CODING_AGENT_DIR="$TMPDIR/pi"
          pi --offline --no-session \
            --extension ${piAgentCommandGuard} \
            --list-models __agent_command_guard_smoke__ \
            > "$TMPDIR/output"
          touch "$out"
        ''
    );
  };
}
