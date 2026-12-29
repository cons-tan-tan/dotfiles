{
  flake.modules.homeManager.agent-guidance =
    { lib, pkgs, ... }:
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
      combinedContext =
        lib.concatStringsSep "\n\n" (
          [ (readContext globalContext) ]
          ++ map (name: readContext (rulesDirectory + "/${name}")) ruleNames
          ++ [ implementation ]
        )
        + "\n";
    in
    assert lib.assertMsg (
      !(builtins.hasAttr implementationFile ruleEntries)
    ) "agents/context/rules/${implementationFile} is generated from simplify";
    {
      key = "modules/features/agents/guidance/home.nix#homeManager.agent-guidance";

      home.file = {
        ".agents/context".source = context;
        ".claude/CLAUDE.md".source = globalContext;
        ".claude/rules".source = "${context}/rules";
        ".codex/AGENTS.md".text = combinedContext;
        ".pi/agent/AGENTS.md".text = combinedContext;
      };
    };
}
