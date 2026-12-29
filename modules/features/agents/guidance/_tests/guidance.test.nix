{
  inputs,
  lib,
  pkgs,
  repoRoot,
}:
let
  mkHome = import ../../../checks/_lib/eval/home-fixture.nix { inherit inputs lib repoRoot; };
  evaluated =
    (mkHome {
      inherit pkgs;
      files = [
        "platform/context.nix"
        "windows/options.nix"
        "agents/guidance/default.nix"
      ];
      modules = hm: [
        hm.platform-context
        hm.home-base
        hm.agent-guidance
        {
          dotfiles.platform = {
            environment = "wsl";
            source = "/source/test";
            standalone = true;
            windows = {
              enable = true;
              username = "test-win";
              homedir = "/mnt/c/Users/test-win";
            };
          };
        }
      ];
    }).config;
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
    builtins.removeAttrs rules [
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
      claudeRules = toString (pkgs.writeTextDir "AGENTS.md" expectedCombinedContext);
      globalStartsAtH1 = true;
      includesInvocation = false;
      rulesStartAtH2 = map (_: true) ruleFragments;
      codexText = expectedCombinedContext;
      piMatchesCodex = true;
      ruleOccurrences = map (_: 1) ruleFragments;
      forces = map (_: false) managedPaths;
    };
  };
  testWindowsGuidanceUsesFilteredRules = {
    expr = map (tree: {
      inherit (tree) source excludes;
    }) evaluated.dotfiles.windows.staticResources.guidance.trees;
    expected = [
      {
        source = "${pkgs.writeTextDir "AGENTS.md" expectedWindowsContext}";
        excludes = [ ];
      }
    ];
  };
}
