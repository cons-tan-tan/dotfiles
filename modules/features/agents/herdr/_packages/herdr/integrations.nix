{
  lib,
  runCommand,
  herdr,
  version,
  platforms,
}:
let
  # Let Herdr generate its native hooks in a throwaway home.
  mkIntegration =
    {
      target,
      description,
      homeDir,
      files,
    }:
    runCommand "herdr-${target}-integration-${version}"
      {
        meta = {
          inherit description;
          homepage = "https://herdr.dev";
          inherit (herdr.meta) license;
          inherit platforms;
        };
      }
      ''
        # Herdr embeds HOME in Claude's hook template. Keep the build path out of it.
        export HOME=home
        mkdir -p "$HOME/${homeDir}"
        XDG_CONFIG_HOME="$PWD/$HOME/.config" ${herdr}/bin/herdr integration install ${target} >/dev/null
        ${lib.concatMapAttrsStringSep "\n" (path: mode: ''
          install -Dm${mode} "$HOME/${homeDir}/${path}" "$out/${path}"
        '') files}
      '';
in
{
  claude = mkIntegration {
    target = "claude";
    description = "Herdr Claude Code native session restore integration hook";
    homeDir = ".claude";
    files = {
      "hooks/herdr-agent-state.sh" = "755";
      "settings.json" = "644";
    };
  };

  codex = mkIntegration {
    target = "codex";
    description = "Herdr Codex native session restore integration hook";
    homeDir = ".codex";
    files."herdr-agent-state.sh" = "755";
  };

  pi = mkIntegration {
    target = "pi";
    description = "Herdr Pi native agent state extension";
    homeDir = ".pi/agent";
    files."extensions/herdr-agent-state.ts" = "644";
  };
}
