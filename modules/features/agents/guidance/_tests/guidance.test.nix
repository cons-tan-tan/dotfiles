{
  configurationTargets,
  flake,
  lib,
  pkgs,
}:
let
  inherit (pkgs.stdenv) hostPlatform;
  target = configurationTargets.${hostPlatform.system};
  selected =
    if hostPlatform.isDarwin then
      let
        darwin = flake.darwinConfigurations.${target.darwin};
      in
      {
        inherit (darwin) pkgs;
        config = darwin.config.home-manager.users.${target.username};
      }
    else
      flake.homeConfigurations.${target.home.wsl};
  evaluated = selected.config;
  inherit (selected.pkgs) writeTextDir;
  contextRoot = ../../../../../agents/context;
  globalContext = contextRoot + "/global.md";
  rulesDirectory = contextRoot + "/rules";
  ruleEntries = builtins.readDir rulesDirectory;
  ruleNames = builtins.filter (name: ruleEntries.${name} == "regular" && lib.hasSuffix ".md" name) (
    builtins.attrNames ruleEntries
  );
  managedPaths = [
    ".agents/context"
    ".claude/rules"
    ".codex/AGENTS.md"
    ".pi/agent/AGENTS.md"
  ];
  stripTrailingNewlines =
    text: if lib.hasSuffix "\n" text then stripTrailingNewlines (lib.removeSuffix "\n" text) else text;
  readFragment = path: stripTrailingNewlines (builtins.readFile path);
  globalFragment = readFragment globalContext;
  skill = builtins.readFile ../../../../../agents/skills/simplify/SKILL.md;
  implementation = builtins.head (
    builtins.match ".*\n(## Implementation scope\n.+)\n\n## When invoked\n.*" skill
  );
  rules = lib.genAttrs ruleNames (name: readFragment (rulesDirectory + "/${name}"));
  ruleFragments = builtins.attrValues rules ++ [ implementation ];
  expectedContext =
    selected:
    lib.concatStringsSep "\n\n" (
      [ globalFragment ] ++ builtins.attrValues selected ++ [ implementation ]
    )
    + "\n";
  expectedCombinedContext = expectedContext rules;
  expectedWindowsContext = expectedContext (
    removeAttrs rules [
      "nix.md"
      "python.md"
      "tools.md"
      "web-fetch.md"
    ]
  );
  codexText = evaluated.home.file.".codex/AGENTS.md".text;
  piText = evaluated.home.file.".pi/agent/AGENTS.md".text;
  count = needle: haystack: builtins.length (lib.splitString needle haystack) - 1;
in
{
  testAgentContextProjectionMatchesDiscoveredFragments = {
    expr = {
      legacyClaudeFile = evaluated.home.file ? ".claude/CLAUDE.md";
      claudeRules = toString evaluated.home.file.".claude/rules".source;
      globalStartsAtH1 = lib.hasPrefix "# " globalFragment;
      includesInvocation = lib.hasInfix "## When invoked" codexText;
      rulesStartAtH2 = map (fragment: lib.hasPrefix "## " fragment) ruleFragments;
      codexText = codexText;
      piMatchesCodex = piText == codexText;
      ruleOccurrences = map (fragment: count fragment codexText) ruleFragments;
      forces = map (path: evaluated.home.file.${path}.force) managedPaths;
    };
    expected = {
      legacyClaudeFile = false;
      claudeRules = toString (writeTextDir "AGENTS.md" expectedCombinedContext);
      globalStartsAtH1 = true;
      includesInvocation = false;
      rulesStartAtH2 = map (_: true) ruleFragments;
      codexText = expectedCombinedContext;
      piMatchesCodex = true;
      ruleOccurrences = map (_: 1) ruleFragments;
      forces = map (_: false) managedPaths;
    };
  };
}
// lib.optionalAttrs hostPlatform.isLinux {
  testWindowsGuidanceUsesFilteredRules = {
    expr =
      let
        guidance = evaluated.dotfiles.windows.staticResources.guidance;
      in
      {
        inherit (guidance) files;
        trees = map (tree: {
          inherit (tree) destination source excludes;
          tracked = builtins.hasContext tree.source;
        }) guidance.trees;
      };
    expected = {
      files = [ ];
      trees = [
        {
          destination = ".claude/rules";
          source = "${writeTextDir "AGENTS.md" expectedWindowsContext}";
          tracked = true;
          excludes = [ ];
        }
      ];
    };
  };
}
