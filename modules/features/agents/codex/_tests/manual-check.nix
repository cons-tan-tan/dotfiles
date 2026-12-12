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
  buildEntries.codex-commit-hook = ciCheck.buildEntry (ciCheck.targets.both "configurations") (
    pkgs.runCommand "codex-commit-hook" { } ''
      ${lib.getExe pkgs.jq} -e --arg policy ${lib.getExe home.dotfiles.agentSkills.commitProfiles.codexHook} '
        any(.hooks.SessionStart[] | select(.matcher == null) | .hooks[];
            .type == "command" and .command == $policy) and
        [.hooks[][].hooks[].command |
          select(. == $policy or contains("herdr-agent-resume"))] == [$policy]
      ' ${home.home.file.".codex/hooks.json".source}
      touch "$out"
    ''
  );
}
