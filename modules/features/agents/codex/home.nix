{
  flake.modules.homeManager.agent-codex =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      herdrCodexIntegration = pkgs.dotfilesPackages.herdr.integrations.codex;

      codexHome = "${config.home.homeDirectory}/.codex";
      configPath = "${codexHome}/config.toml";
      hooksJsonPath = "${codexHome}/hooks.json";

      mkMergePayload = import ./_lib/merge-payload.nix;
      commandPolicy = config.dotfiles.agentCommandPolicyCompiled;
      commandPolicyInterface = import ../base/_interface/command-policy.nix;
      guardHook = commandPolicyInterface.mkGuard {
        inherit lib pkgs;
        policy = commandPolicy.guardPolicy;
      };
      jsonFormat = pkgs.formats.json { };
      herdrHookPath = "${codexHome}/herdr-agent-state.sh";
      herdrSettings = import ../herdr/_interface/session-hook.nix {
        inherit lib pkgs;
      };
      herdrHookCommand = herdrSettings.mkSessionHookCommand herdrHookPath;
      resumeHook = herdrSettings.mkResumeHookCommand config.xdg.dataHome "codex";

      commitProfiles = config.dotfiles.agentSkills.commitProfiles;
      codex = pkgs.dotfilesPackages.codex.mkWrappedPackage { inherit commitProfiles; };
      agentPackageSources = import ../base/_interface/package-sources.nix;
      agentConfigHelper = pkgs.callPackage agentPackageSources.configHelper { };

      codexRulesFile = pkgs.writeText "codex-default.rules" commandPolicy.codexRulesContent;
      codexRulesDir =
        pkgs.runCommand "codex-rules"
          {
            nativeBuildInputs = [ pkgs.codex ];
          }
          ''
            export HOME="$TMPDIR/home"
            mkdir -p "$HOME/.codex" "$out"
            cp ${codexRulesFile} "$out/default.rules"
            ln -s "$out" "$HOME/.codex/rules"

            # 実配置と同じ directory symlink を経由し、導入する Codex 自身で
            # Starlark 構文と inline match contract を検証する。
            codex execpolicy check \
              --resolve-host-executables \
              --rules "$HOME/.codex/rules/default.rules" \
              -- rg --files >/dev/null
          '';

      baseMergePayloadJson = jsonFormat.generate "codex-config-merge-base.json" (mkMergePayload {
        inherit codexHome;
        settings = config.dotfiles.codex.settings;
      });

      baseHooksJson = jsonFormat.generate "codex-hooks-base.json" { hooks = { }; };

      hooksJson =
        pkgs.runCommand "codex-hooks.json"
          {
            nativeBuildInputs = [ agentConfigHelper ];
          }
          ''
            ${lib.getExe agentConfigHelper} codex apply-hook-manifest \
              --manifest ${managedHookManifest} \
              ${baseHooksJson} \
              > "$out"
          '';

      managedHookManifest = jsonFormat.generate "codex-managed-hook-manifest.json" (
        [
          {
            eventName = "sessionStart";
            handlerType = "command";
            matcher = null;
            command = herdrHookCommand;
            timeoutSec = 10;
          }
          {
            eventName = "preToolUse";
            handlerType = "command";
            matcher = "Bash";
            command = guardHook.command;
            timeoutSec = 10;
          }
        ]
        ++ lib.optionals (config.dotfiles.platform.environment == "wsl") (
          lib.mapAttrsToList
            (eventName: hook: {
              inherit eventName;
              handlerType = "command";
              matcher = null;
              command = resumeHook hook;
              timeoutSec = 10;
            })
            {
              sessionStart = "SessionStart";
              userPromptSubmit = "UserPromptSubmit";
            }
        )
      );

      hooksConfig = pkgs.callPackage ./_packages/hooks-config.nix {
        inherit
          agentConfigHelper
          baseMergePayloadJson
          codexSchema
          hooksJson
          hooksJsonPath
          managedHookManifest
          ;
      };

      # 検証に使う schema は、実際に導入する Codex CLI と同じ source tag から取り出す。
      # developers.openai.com の live schema を直接固定すると、サイト更新だけで
      # インストール済み Codex と検証 schema がズレるため。
      codexSchema = pkgs.runCommand "codex-config-schema.json" { } ''
        cp ${pkgs.codex.src}/codex-rs/core/config.schema.json $out
      '';
    in
    {
      key = "modules/features/agents/codex/home.nix#homeManager.agent-codex";

      home.packages = [
        codex
      ]
      ++ lib.optional pkgs.stdenv.hostPlatform.isDarwin pkgs.dotfilesPackages.codex-app;

      # Codex は読むだけなので read-only symlink で良い。
      home.file.".codex/hooks.json".source = hooksJson;
      home.file.".codex/herdr-agent-state.sh".source = "${herdrCodexIntegration}/herdr-agent-state.sh";

      # user layer の rules directory 全体を read-only symlink にし、対話操作による
      # default.rules への追記ではなく Nix の SSOT だけから変更する。trusted project
      # など別 layer の rules は Codex の仕様どおり追加で読み込まれる。
      home.file.".codex/rules" = {
        source = codexRulesDir;
        recursive = false;
      };

      # Install Herdr as a standalone skill; its policy prevents implicit invocation.
      # Codex's skill scanner follows directory symlinks but skips symlinked SKILL.md
      # files, so link the directory without recursive expansion.
      home.file.".codex/skills/herdr".source = pkgs.dotfilesPackages.herdr.agent.skill;

      # Keep both artifacts immutable; only the enabled path changes per process.
      home.file.".codex/skills/commit-profiles/standard/commit" = lib.mkIf (commitProfiles != null) {
        source = commitProfiles.standard;
      };
      home.file.".codex/skills/commit-profiles/fine-grained/commit" = lib.mkIf (commitProfiles != null) {
        source = commitProfiles.fineGrained;
      };
      dotfiles.codex.settings.skills.config = lib.optionals (commitProfiles != null) [
        {
          path = "${commitProfiles.fineGrained}/SKILL.md";
          enabled = false;
        }
      ];

      # Keep config.toml writable for Codex's runtime-owned settings. Run the
      # entire transaction through HM's dry-run boundary, after linkGeneration
      # creates ~/.codex even on a first activation.
      # Darwin app-server synchronizes CFPreferences, which Nix's build sandbox
      # isolates. Generate state at activation there without relaxing the sandbox;
      # Linux can retain a cached build-time payload from the same generator.
      home.activation.codexHooksConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
        run ${lib.getExe hooksConfig.reconcile} ${lib.escapeShellArg configPath} \
          ${
            if pkgs.stdenv.hostPlatform.isDarwin then
              "--state-generator ${lib.escapeShellArg (lib.getExe hooksConfig.generateState)}"
            else
              "--payload ${lib.escapeShellArg hooksConfig.mergePayload}"
          }
      '';
    };
}
