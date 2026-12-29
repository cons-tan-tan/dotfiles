{
  lib,
  writeText,
  runCommand,
  src,
  version,
  platforms,
}:
let
  homepage = "https://herdr.dev";
  license = lib.licenses.asl20;
  skillSource = "${src}/skills/herdr";
  pluginBase = {
    name = "herdr";
    inherit version homepage;
    description = "Control herdr from inside herdr-managed panes.";
    author = {
      name = "Ogulcan Celik";
    };
    repository = "https://github.com/herdrdev/herdr";
    license = license.spdxId;
    keywords = [
      "herdr"
      "terminal"
      "agents"
    ];
  };
  pluginInterface = {
    displayName = "Herdr";
    shortDescription = "Control herdr workspaces, tabs, panes, and agent state.";
    longDescription = "Adds the Herdr agent skill for controlling Herdr workspaces, tabs, panes, agent sessions, and local socket state from inside a Herdr-managed pane.";
    developerName = pluginBase.author.name;
    category = "Productivity";
    capabilities = [
      "Terminal"
      "Agent orchestration"
    ];
    websiteURL = homepage;
  };
  claudePluginJson = writeText "herdr-claude-plugin.json" (builtins.toJSON pluginBase);
  codexPluginJson = writeText "herdr-codex-plugin.json" (
    builtins.toJSON (
      pluginBase
      // {
        skills = "./skills/";
        interface = pluginInterface;
      }
    )
  );
  # Require explicit Codex invocation instead of toggling skills.config by environment.
  codexInvocationPolicy = writeText "herdr-openai.yaml" ''
    policy:
      allow_implicit_invocation: false
  '';
  plugin =
    runCommand "herdr-agent-plugin-${version}"
      {
        meta = {
          description = "Herdr skill packaged as a Claude Code and Codex local plugin";
          inherit homepage license platforms;
        };
      }
      ''
        mkdir -p "$out/.claude-plugin" "$out/.codex-plugin" "$out/skills/herdr"
        cp ${skillSource}/SKILL.md "$out/skills/herdr/SKILL.md"
        cp ${claudePluginJson} "$out/.claude-plugin/plugin.json"
        cp ${codexPluginJson} "$out/.codex-plugin/plugin.json"
      '';
in
{
  inherit plugin;

  skill =
    runCommand "herdr-agent-skill-${version}"
      {
        src = skillSource;
        meta = {
          description = "Herdr agent skill without plugin metadata";
          inherit homepage license platforms;
        };
      }
      ''
        mkdir -p "$out/agents"
        cp ${skillSource}/SKILL.md "$out/SKILL.md"
        cp ${codexInvocationPolicy} "$out/agents/openai.yaml"
      '';
}
