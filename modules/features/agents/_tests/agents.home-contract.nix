{ lib }:
{
  describe =
    target:
    let
      inherit (target) config;
      inherit (config.home) activation;
      claude = activation.claudeHooksDirectoryMigration;
      claudeCode = config.programs.claude-code;
      codexPlugin = config.home.file."${claudeCode.configDir}/skills/codex";
      codex = activation.codexHooksConfig;
      guidance = activation.migrateWindowsGuidance;
      windowsHome = config.dotfiles.platform.windows.homedir;
      dotfilesSource = builtins.unsafeDiscardStringContext (toString config.dotfiles.platform.source);
      oldGenExpansion = "$" + "{oldGenPath-}";
      passesOldGeneration = lib.hasInfix " OLD_GEN_PATH=\"${oldGenExpansion}\" ";
    in
    {
      claude = {
        usesConfiguredPackage = claudeCode.finalPackage == claudeCode.package;
        personalPlugin = {
          inherit (codexPlugin) target recursive;
        };
        before = claude.before;
        executable = lib.hasInfix "/bin/migrate-claude-hooks-directory" claude.data;
        claudeHome = lib.hasInfix "CLAUDE_HOME=${lib.escapeShellArg "${config.home.homeDirectory}/.claude"}" claude.data;
        dotfilesDir = lib.hasInfix "DOTFILES_DIR=${lib.escapeShellArg dotfilesSource}" claude.data;
        oldGeneration = passesOldGeneration claude.data;
      };
      windowsGuidance = lib.optionalAttrs (activation ? migrateWindowsGuidance) {
        inherit (guidance) after;
        dryRunBoundary = lib.hasPrefix "run " guidance.data;
        executable = lib.hasSuffix "/bin/migrate-windows-guidance" (lib.trim guidance.data);
        windowsHome = lib.hasInfix " WINDOWS_HOME=${lib.escapeShellArg windowsHome} " guidance.data;
        oldGeneration = passesOldGeneration guidance.data;
      };
      codex = {
        after = codex.after;
        stateAtActivation = lib.hasInfix "--state-generator " codex.data;
        prebuiltState = lib.hasInfix "--payload " codex.data;
        dryRunBoundary = lib.hasPrefix "run " codex.data;
        configPath = lib.hasInfix (lib.escapeShellArg "${config.home.homeDirectory}/.codex/config.toml") codex.data;
      };
    };
  expected = facts: {
    claude = {
      usesConfiguredPackage = true;
      personalPlugin = {
        target = ".claude/skills/codex";
        recursive = false;
      };
      before = [ "checkLinkTargets" ];
      executable = true;
      claudeHome = true;
      dotfilesDir = true;
      oldGeneration = true;
    };
    windowsGuidance = lib.optionalAttrs facts.windows.enable {
      after = [ "deployWindowsCompanionStatic" ];
      dryRunBoundary = true;
      executable = true;
      windowsHome = true;
      oldGeneration = true;
    };
    codex = {
      after = [ "linkGeneration" ];
      stateAtActivation = lib.hasSuffix "-darwin" facts.system;
      prebuiltState = !lib.hasSuffix "-darwin" facts.system;
      dryRunBoundary = true;
      configPath = true;
    };
  };
}
