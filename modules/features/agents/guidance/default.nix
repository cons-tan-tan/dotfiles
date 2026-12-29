{
  flake.modules.homeManager.agent-guidance =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      contextRoot = ../../../../agents/context;
      globalContext = contextRoot + "/global.md";
      rulesDirectory = contextRoot + "/rules";
      ruleEntries = builtins.readDir rulesDirectory;
      ruleNames = builtins.filter (name: ruleEntries.${name} == "regular" && lib.hasSuffix ".md" name) (
        builtins.attrNames ruleEntries
      );
      stripTrailingNewlines =
        text: if lib.hasSuffix "\n" text then stripTrailingNewlines (lib.removeSuffix "\n" text) else text;
      readContext = path: stripTrailingNewlines (builtins.readFile path);
      inherit (import ../skills/_interface/payload.nix) localSkillsRoot;
      implementationFile = "implementation.md";
      implementation = import ./_lib/implementation-rule.nix { inherit lib; } (
        builtins.readFile (localSkillsRoot + "/simplify/SKILL.md")
      );
      context = pkgs.symlinkJoin {
        name = "agent-context";
        paths = [
          contextRoot
          (pkgs.writeTextDir "rules/${implementationFile}" "${implementation}\n")
        ];
      };
      renderContext =
        names:
        lib.concatStringsSep "\n\n" (
          [ (readContext globalContext) ]
          ++ map (name: readContext (rulesDirectory + "/${name}")) names
          ++ [ implementation ]
        )
        + "\n";
      combinedContext = renderContext ruleNames;
      claudeRules = pkgs.writeTextDir "AGENTS.md";
      windows = config.dotfiles.platform.windows;
      windowsRuleNames = lib.subtractLists [
        "nix.md"
        "python.md"
        "tools.md"
        "web-fetch.md"
      ] ruleNames;
      migrateWindowsGuidance = pkgs.writeShellApplication {
        name = "migrate-windows-guidance";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.diffutils
        ];
        text = builtins.readFile ./_scripts/migrate-windows-guidance.sh;
      };
    in
    assert lib.assertMsg (
      !(builtins.hasAttr implementationFile ruleEntries)
    ) "agents/context/rules/${implementationFile} is generated from simplify";
    {
      key = "modules/features/agents/guidance/default.nix#homeManager.agent-guidance";

      home.file = {
        ".agents/context".source = context;
        ".claude/rules".source = claudeRules combinedContext;
        ".codex/AGENTS.md".text = combinedContext;
        ".pi/agent/AGENTS.md".text = combinedContext;
      };

      dotfiles.windows.staticResources = lib.mkIf windows.enable {
        guidance.trees = [
          {
            source = "${claudeRules (renderContext windowsRuleNames)}";
            destination = ".claude/rules";
          }
        ];
      };

      home.activation = lib.mkIf windows.enable {
        migrateWindowsGuidance = lib.hm.dag.entryAfter [ "deployWindowsCompanionStatic" ] ''
          run ${pkgs.coreutils}/bin/env \
            WINDOWS_HOME=${lib.escapeShellArg windows.homedir} \
            OLD_GEN_PATH="''${oldGenPath-}" \
            ${lib.getExe migrateWindowsGuidance}
        '';
      };
    };
}
