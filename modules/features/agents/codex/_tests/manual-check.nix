{
  ciCheck,
  currentTargets,
  flake,
  lib,
  pkgs,
  username,
}:
let
  home =
    if pkgs.stdenv.hostPlatform.isDarwin then
      flake.darwinConfigurations.${currentTargets.darwin}.config.home-manager.users.${username}
    else
      flake.homeConfigurations.${currentTargets.home.wsl}.config;
in
{
  owner = "Codex hook checks";
  artifacts = [ ];
  buildEntries.codex-session-hooks = ciCheck.buildEntry (ciCheck.targets.both "configurations") (
    pkgs.runCommand "codex-session-hooks" { } ''
      ${lib.getExe pkgs.jq} -e '
        any(.hooks.SessionStart[] | select(.matcher == null) | .hooks[];
            .type == "command" and (.command | contains("herdr-agent-state.sh"))) and
        all(.hooks[][].hooks[].command; contains("herdr-agent-resume") | not)
      ' ${home.home.file.".codex/hooks.json".source}
      touch "$out"
    ''
  );
}
