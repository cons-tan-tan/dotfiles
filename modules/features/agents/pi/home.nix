{
  flake.modules.homeManager.agent-pi =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      models = config.dotfiles.agentModels;
      payload = import ./_interface/payload.nix;
      piFamily = pkgs.dotfilesPackages.pi;
      piPnpm = piFamily.packageManager;

      herdrSkillLoader = pkgs.replaceVars payload.herdrSkillLoader {
        herdrSkillPath = "${pkgs.dotfilesPackages.herdr.agent.plugin}/skills/herdr";
      };
      herdrPiIntegration = pkgs.dotfilesPackages.herdr.integrations.pi;
      commitProfiles = config.dotfiles.agentSkills.commitProfiles;
      commandPolicy = config.dotfiles.agentCommandPolicyCompiled;
      commandPolicyInterface = import ../base/_interface/command-policy.nix;
      guardHook = commandPolicyInterface.mkGuard {
        inherit lib pkgs;
        policy = commandPolicy.guardPolicy;
      };
      commandGuard = pkgs.replaceVars payload.agentCommandGuard {
        guardBin = lib.getExe guardHook.guard;
        guardPolicy = guardHook.policyFile;
      };
    in
    {
      key = "modules/features/agents/pi/home.nix#homeManager.agent-pi";

      programs.pi-coding-agent = {
        enable = true;
        package = piFamily.mkWrappedPackage {
          packageDir = "${config.home.homeDirectory}/.pi/agent/package";
        };
        # Keep Pi from persisting interactive changes to these declarative settings.
        mutableSettings = false;
        settings = {
          defaultProvider = models.pi.provider;
          defaultModel = models.pi.model;
          defaultThinkingLevel = models.pi.thinkingLevel;
          # Use the isolated pnpm even when the login shell provides its own.
          npmCommand = [ "${piPnpm}/bin/pnpm" ];
          extensions = [ "~/.pi/agent/extensions" ];
          packages = [
            "npm:pi-skillrefs@0.1.3"
            "npm:pi-web-access@0.10.7"
          ];
          enableInstallTelemetry = false;
        };
      };

      home.file.".pi/agent/package".source = "${pkgs.pi}/libexec/pi";

      home.file.".pi/agent/extensions/herdr-skill-loader.ts".source = herdrSkillLoader;

      home.file.".pi/agent/extensions/commit-skill-loader.ts" = lib.mkIf (commitProfiles != null) {
        source = pkgs.replaceVars payload.commitSkillLoader {
          commitProfileSelector = lib.getExe commitProfiles.selector;
          commitProfileArtifacts = toString commitProfiles.artifacts;
        };
      };

      home.file.".pi/agent/extensions/agent-command-guard.ts".source = commandGuard;

      home.file.".pi/agent/extensions/herdr-agent-state.ts".source =
        "${herdrPiIntegration}/extensions/herdr-agent-state.ts";
    };
}
